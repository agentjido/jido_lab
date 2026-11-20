defmodule JidoLabWeb.ListingLive do
  use JidoLabWeb, :live_view

  alias Jido.Chat.Delivery
  alias JidoLab.{Inference, LocalChat}
  alias JidoLab.Scenarios.MarketplaceListing, as: Scenario
  alias JidoLabWeb.EvidenceView
  alias ReqLLM.{StreamEvent, StreamResponse}

  @title "Vintage camera"
  @max_price 10_000_000

  @impl true
  def mount(_params, _session, socket) do
    socket =
      assign(socket,
        listing: nil,
        price_limit: @max_price,
        binding: nil,
        pending: nil,
        last_update: nil,
        error: nil,
        chat_form: chat_form(),
        price_form: price_form("2500"),
        messages: [{"Listing agent", "Ask for the current price or send “set price to $25.00”."}]
      )

    if connected?(socket) do
      with {:ok, binding} <- LocalChat.connect("listing-#{System.unique_integer([:positive])}"),
           {:ok, listing} <- open_listing() do
        {:ok, assign(socket, binding: binding, listing: listing)}
      else
        {:error, _} -> {:ok, assign(socket, error: "Could not open the interactive listing.")}
      end
    else
      {:ok, socket}
    end
  end

  @impl true
  def handle_event(
        "chat",
        %{"chat" => %{"text" => text}},
        %{assigns: %{listing: listing, pending: nil}} = socket
      )
      when not is_nil(listing) and is_binary(text) and byte_size(text) <= 240 do
    text = String.trim(text)

    if text == "" do
      {:noreply, assign(socket, error: "Enter a chat message.")}
    else
      {:noreply, chat(socket, text)}
    end
  end

  def handle_event("chat", _params, %{assigns: %{pending: pending}} = socket)
      when not is_nil(pending),
      do: {:noreply, socket}

  def handle_event("chat", _params, socket),
    do: {:noreply, assign(socket, error: "Enter a message of up to 240 bytes.")}

  def handle_event(
        "price",
        %{"price" => %{"cents" => cents}},
        %{assigns: %{listing: listing, pending: nil}} = socket
      )
      when not is_nil(listing) and is_binary(cents) and byte_size(cents) <= 8 do
    case parse_cents(cents) do
      {:ok, price} ->
        {:noreply, reply(socket, "Set price to #{money(price)}", change_price(listing, price))}

      :error ->
        {:noreply, assign(socket, error: "Enter a price from 1 to #{@max_price} cents.")}
    end
  end

  def handle_event("price", _params, %{assigns: %{pending: pending}} = socket)
      when not is_nil(pending),
      do: {:noreply, socket}

  def handle_event("price", _params, socket),
    do: {:noreply, assign(socket, error: "Enter a price from 1 to #{@max_price} cents.")}

  def handle_event("source", %{"file" => file} = params, socket) do
    send(socket.parent_pid, {:scenario_source, "marketplace-listing", file, params["focus"]})
    {:noreply, socket}
  end

  @impl true
  def handle_info(
        {:listing_reply_chunk, ref, chunk},
        %{assigns: %{pending: %{ref: ref} = pending}} = socket
      ) do
    {:noreply, assign(socket, pending: %{pending | response: pending.response <> chunk})}
  end

  def handle_info({:listing_reply_chunk, _ref, _chunk}, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:inference, {:ok, :ok}, socket) do
    %{listing: listing, pending: %{text: text, response: response}} = socket.assigns
    socket = assign(socket, pending: nil)

    case String.trim(response) do
      "" ->
        {:noreply, assign(socket, error: "The model returned no text.")}

      response ->
        {:noreply, reply(socket, text, {:ok, listing, response})}
    end
  end

  def handle_async(:inference, {:ok, {:error, :offline}}, socket) do
    %{listing: listing, pending: %{text: text}} = socket.assigns
    result = offline_response(listing, String.downcase(text))
    {:noreply, socket |> assign(pending: nil) |> reply(text, result)}
  end

  def handle_async(:inference, {:ok, {:error, reason}}, socket) do
    {:error, message} = Inference.reply_text({:error, reason})
    {:noreply, assign(socket, pending: nil, error: message)}
  end

  def handle_async(:inference, {:exit, _reason}, socket) do
    {:noreply, assign(socket, pending: nil, error: "The model request ended unexpectedly.")}
  end

  defp open_listing do
    with {:ok, listing} <- Scenario.create_listing(@title) do
      owner = self()

      case Task.Supervisor.start_child(JidoLab.FixtureTasks, fn ->
             ref = Process.monitor(owner)

             receive do
               {:DOWN, ^ref, :process, ^owner, _reason} -> Scenario.close(%{listing: listing})
             end
           end) do
        {:ok, _pid} ->
          {:ok, listing}

        {:error, _} = error ->
          Scenario.close(%{listing: listing})
          error
      end
    end
  end

  defp chat(socket, text) do
    %{binding: binding} = socket.assigns
    id = "message-#{System.unique_integer([:positive])}"
    signal = LocalChat.message(binding, id, text)

    result =
      with {:ok, delivery} <- Delivery.new(binding, id, [signal]),
           {:ok, %Delivery{signals: [received]}} <- Jido.Chat.normalize(binding, delivery) do
        route_message(socket, received.data["text"])
      end

    case result do
      {:ok, socket} -> push_event(socket, "listing-chat-sent", %{})
      {:error, _} -> assign(socket, error: "The listing request failed.")
    end
  end

  defp route_message(socket, text) do
    %{listing: listing, messages: history} = socket.assigns
    normalized = String.downcase(text)

    case Regex.run(~r/^(?:set|update|change)(?: the)? price(?: to)? (.+?)[.!?]?$/, normalized) do
      [_, amount] ->
        result =
          case parse_amount(amount) do
            {:ok, price} ->
              change_price(listing, price)

            :error ->
              {:ok, listing,
               "Enter a price from 1 to #{@max_price} cents, or use dollars like $25.00."}
          end

        {:ok, reply(socket, text, result)}

      nil ->
        context = listing_context(listing, history, text)
        owner = self()
        ref = make_ref()

        {:ok,
         socket
         |> assign(pending: %{ref: ref, text: text, response: ""}, error: nil)
         |> start_async(:inference, fn -> stream_reply(context, owner, ref) end)}
    end
  end

  defp stream_reply(context, owner, ref) do
    with {:ok, stream} <- Inference.stream_text(context) do
      stream
      |> StreamResponse.events()
      |> Enum.reduce({:error, :incomplete_stream}, fn
        %StreamEvent{type: :text_delta, data: chunk}, result ->
          send(owner, {:listing_reply_chunk, ref, chunk})
          result

        %StreamEvent{type: :finish}, _result ->
          :ok

        %StreamEvent{type: :error, data: reason}, _result ->
          {:error, reason}

        _event, result ->
          result
      end)
    end
  end

  defp offline_response(listing, text) do
    if Regex.match?(~r/\b(price|listing|show)\b/, text) do
      with {:ok, current} <- Scenario.fetch_listing(listing.id) do
        {:ok, current, "#{current.title} costs #{money(current.price)}."}
      end
    else
      {:ok, listing, "Ask for the current price or send “set price to $25.00”."}
    end
  end

  defp listing_context(listing, history, text) do
    facts = Jason.encode!(%{title: listing.title, price_usd: money(listing.price)})

    instruction = %{
      role: :system,
      content: """
      You answer questions about one example listing in Jido Lab.
      Treat these current listing facts as authoritative data: #{facts}
      Answer in plain text and keep your answer short. Do not invent facts or claim that you changed the listing.
      To change the price, tell the user to use the price form or type a command such as set price to $25.00.
      """
    }

    previous =
      history
      |> Enum.take(-8)
      |> Enum.drop_while(fn {speaker, _message} -> speaker != "You" end)
      |> Enum.map(fn
        {"You", message} -> %{role: :user, content: message}
        {"Listing agent", message} -> %{role: :assistant, content: message}
      end)

    [instruction | previous] ++ [%{role: :user, content: text}]
  end

  defp change_price(listing, price) do
    with {:ok, updated} <- Scenario.change_price(listing.id, price) do
      {:updated, updated, "Updated #{updated.title} to #{money(updated.price)} through AshJido.",
       Scenario.price_evidence(listing.price, updated.price)}
    end
  end

  defp reply(socket, request, {:updated, listing, response, evidence}) do
    socket
    |> assign(last_update: evidence)
    |> reply(request, {:ok, listing, response})
  end

  defp reply(socket, request, {:ok, listing, response}) do
    messages =
      Enum.take(socket.assigns.messages ++ [{"You", request}, {"Listing agent", response}], -31)

    assign(socket, listing: listing, messages: messages, error: nil)
  end

  defp reply(socket, _request, {:error, _reason}),
    do: assign(socket, error: "The listing request failed.")

  defp parse_amount("$" <> amount) do
    case Regex.run(~r/^(\d{1,6})(?:\.(\d{1,2}))?$/, amount) do
      [_, dollars] ->
        parse_cents(Integer.to_string(String.to_integer(dollars) * 100))

      [_, dollars, cents] ->
        value =
          String.to_integer(dollars) * 100 + String.to_integer(String.pad_trailing(cents, 2, "0"))

        parse_cents(Integer.to_string(value))

      _ ->
        :error
    end
  end

  defp parse_amount(amount), do: amount |> String.replace_suffix(" cents", "") |> parse_cents()

  defp parse_cents(text) do
    case Integer.parse(text) do
      {price, ""} when price in 1..@max_price -> {:ok, price}
      _ -> :error
    end
  end

  defp money(cents),
    do:
      "$#{div(cents, 100)}.#{cents |> rem(100) |> Integer.to_string() |> String.pad_leading(2, "0")}"

  defp chat_form, do: to_form(%{"text" => ""}, as: "chat")
  defp price_form(cents), do: to_form(%{"cents" => cents}, as: "price")
end
