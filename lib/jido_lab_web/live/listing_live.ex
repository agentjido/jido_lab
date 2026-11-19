defmodule JidoLabWeb.ListingLive do
  use JidoLabWeb, :live_view

  alias Jido.Chat.Delivery
  alias JidoLab.{Inference, LocalChat}
  alias JidoLab.Inference.Settings
  alias ReqLLM.Context
  alias JidoLab.Scenarios.MarketplaceListing, as: Scenario

  @title "Vintage camera"
  @max_price 10_000_000

  @impl true
  def mount(_params, _session, socket) do
    socket =
      assign(socket,
        listing: nil,
        price_limit: @max_price,
        binding: nil,
        model: Settings.current(),
        pending: nil,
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

  @impl true
  def handle_async(:inference, {:ok, {:ok, response}}, socket) do
    %{listing: listing, pending: text} = socket.assigns
    {:noreply, socket |> assign(pending: nil) |> reply(text, {:ok, listing, response})}
  end

  def handle_async(:inference, {:ok, {:error, message}}, socket) do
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
    %{"mode" => mode} = model = Settings.current()
    socket = assign(socket, model: model)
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

      nil when mode == "offline" ->
        {:ok, reply(socket, text, offline_response(listing, normalized))}

      nil ->
        context = listing_context(listing, history, text)

        {:ok,
         socket
         |> assign(pending: text, error: nil)
         |> start_async(:inference, fn -> Inference.text(model, context) end)}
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

    instruction =
      Context.system("""
      You answer questions about one example listing in Jido Lab.
      Treat these current listing facts as authoritative data: #{facts}
      Answer in plain text and keep your answer short. Do not invent facts or claim that you changed the listing.
      To change the price, tell the user to use the price form or type a command such as set price to $25.00.
      """)

    previous =
      history
      |> Enum.take(-8)
      |> Enum.drop_while(fn {speaker, _message} -> speaker != "You" end)
      |> Enum.map(fn
        {"You", message} -> Context.user(message)
        {"Listing agent", message} -> Context.assistant(message)
      end)

    Context.new([instruction | previous] ++ [Context.user(text)])
  end

  defp change_price(listing, price) do
    with {:ok, updated} <- Scenario.change_price(listing.id, price) do
      {:ok, updated, "Updated #{updated.title} to #{money(updated.price)} through AshJido."}
    end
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

  @impl true
  def render(assigns) do
    ~H"""
    <section id="interactive-listing" class="panel listing-panel" aria-labelledby="listings-title">
      <h2 id="listings-title">Interactive listing</h2>
      <table :if={@listing} class="listing-table">
        <thead>
          <tr>
            <th scope="col">Listing</th>
            <th scope="col">Listing ID</th>
            <th scope="col">Price</th>
          </tr>
        </thead>
        <tbody>
          <tr id="interactive-listing-row">
            <th scope="row">{@listing.title}</th>
            <td><code>{@listing.id}</code></td>
            <td class="listing-price">{money(@listing.price)}</td>
          </tr>
        </tbody>
      </table>
      <p :if={!@listing && !@error} role="status">Loading the listing…</p>
      <.form
        :if={@listing}
        for={@price_form}
        id="listing-price"
        phx-submit="price"
        class="listing-form"
      >
        <div>
          <label for={@price_form[:cents].id}>New price in cents</label>
          <input
            type="number"
            id={@price_form[:cents].id}
            name={@price_form[:cents].name}
            value={@price_form[:cents].value}
            min="1"
            max={@price_limit}
            required
          />
        </div>
        <button type="submit" phx-disable-with="Updating…" disabled={@pending != nil}>Update price</button>
      </.form>

      <div :if={@listing} class="listing-chat">
        <div class="panel-heading">
          <h3>Listing chat</h3>
          <span class="muted listing-model">{Inference.label(@model)}</span>
        </div>
        <ol id="listing-messages" class="chat-messages" role="log" aria-label="Listing chat messages">
          <li :for={{speaker, text} <- @messages} class={if speaker == "You", do: "outgoing"}>
            <strong>{speaker}</strong><span>{text}</span>
          </li>
          <li :if={@pending} class="outgoing"><strong>You</strong><span>{@pending}</span></li>
          <li :if={@pending} role="status">Waiting for the model…</li>
        </ol>
        <.form
          for={@chat_form}
          id="listing-chat"
          phx-submit="chat"
          phx-hook="ListingChat"
          class="listing-form"
        >
          <div>
            <label for={@chat_form[:text].id}>Message</label>
            <input
              id={@chat_form[:text].id}
              name={@chat_form[:text].name}
              value={@chat_form[:text].value}
              placeholder="What is the current price?"
              maxlength="240"
              required
            />
          </div>
          <button
            type="submit"
            class="primary"
            phx-disable-with="Sending…"
            disabled={@pending != nil}
          >Send</button>
        </.form>
      </div>
      <p :if={@error} role="alert" class="error">{@error}</p>
    </section>
    """
  end
end
