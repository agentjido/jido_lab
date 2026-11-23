defmodule Jido.Lab.Web.SupportDeskLive do
  use Jido.Lab.Web, :live_view

  alias Jido.Lab.Web.EvidenceView

  alias Jido.Lab.SupportDesk
  alias Jido.Lab.SupportDesk.Runtime

  @checking SupportDesk.checking_signal()
  @refresh_ms 1_000

  @impl true
  def mount(_params, _session, socket) do
    customers = SupportDesk.customers()
    [{customer, name} | _] = customers
    topic = "support-desk:reply:" <> Jido.Id.uuid7()

    socket =
      assign(socket,
        customers: customers,
        customer: customer,
        customer_name: name,
        ticket: nil,
        runtime: nil,
        queue: [],
        topic: topic,
        form: message_form(""),
        pending: nil,
        error: nil,
        read_error: nil
      )

    if connected?(socket) do
      Phoenix.PubSub.subscribe(Jido.Lab.PubSub, topic)
      schedule_refresh()
    end

    {:ok, refresh(socket)}
  end

  @impl true
  def handle_event("customer", %{"id" => id}, %{assigns: %{pending: nil}} = socket) do
    case List.keyfind(socket.assigns.customers, id, 0) do
      {^id, name} ->
        {:noreply,
         socket
         |> assign(customer: id, customer_name: name, form: message_form(""), error: nil)
         |> refresh()}

      nil ->
        {:noreply, socket}
    end
  end

  def handle_event(
        "send",
        %{"message" => %{"body" => body}},
        %{assigns: %{pending: nil, customer: customer}} = socket
      )
      when is_binary(body) and byte_size(body) <= 8_000 do
    context = %{jido_ai_dispatch: {:pubsub, target: Jido.Lab.PubSub, topic: socket.assigns.topic}}

    {:noreply,
     socket
     |> assign(pending: :reply, form: message_form(body), error: nil)
     |> start_async(:reply, fn -> SupportDesk.post_reply(Runtime, customer, body, context) end)}
  end

  def handle_event("send", _params, %{assigns: %{pending: nil}} = socket),
    do: {:noreply, assign(socket, error: reply_error(:invalid_message))}

  def handle_event(
        "status",
        %{"action" => action},
        %{assigns: %{pending: nil, customer: customer, ticket: %{messages: [_ | _]}}} = socket
      )
      when action in ["resolve", "escalate"] do
    {:noreply,
     socket
     |> assign(pending: :status, error: nil)
     |> start_async(:status, fn -> SupportDesk.update_ticket(Runtime, customer, action) end)}
  end

  def handle_event("source", %{"file" => file} = params, socket) do
    send(socket.parent_pid, {:scenario_source, "support-desk", file, params["focus"]})
    {:noreply, socket}
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_info(%Jido.Signal{type: @checking}, %{assigns: %{pending: :reply}} = socket),
    do: {:noreply, assign(socket, pending: :checking)}

  def handle_info(%Jido.Signal{}, socket), do: {:noreply, socket}

  def handle_info(:refresh_desk, socket) do
    schedule_refresh()
    {:noreply, refresh(socket)}
  end

  @impl true
  def handle_async(:reply, {:ok, {:ok, _reply}}, socket) do
    {:noreply, socket |> assign(pending: nil, form: message_form("")) |> refresh()}
  end

  def handle_async(:reply, {:ok, {:error, reason}}, socket),
    do: {:noreply, socket |> assign(pending: nil, error: reply_error(reason)) |> refresh()}

  def handle_async(:reply, {:exit, _reason}, socket),
    do: {:noreply, socket |> assign(pending: nil, error: reply_error(:unavailable)) |> refresh()}

  def handle_async(:status, {:ok, :ok}, socket),
    do: {:noreply, socket |> assign(pending: nil) |> refresh()}

  def handle_async(:status, _result, socket) do
    {:noreply,
     socket |> assign(pending: nil, error: "Could not change the ticket status.") |> refresh()}
  end

  defp refresh(socket) do
    customer = socket.assigns.customer

    with {:ok, ticket} <- SupportDesk.ticket(Runtime, customer),
         {:ok, queue} <- SupportDesk.human_queue(Runtime) do
      assign(socket,
        ticket: ticket,
        queue: queue,
        runtime: SupportDesk.runtime(Runtime, customer),
        read_error: nil
      )
    else
      {:error, _reason} ->
        assign(socket,
          ticket: nil,
          runtime: nil,
          queue: [],
          read_error: "Could not load the support desk."
        )
    end
  end

  defp schedule_refresh, do: Process.send_after(self(), :refresh_desk, @refresh_ms)
  defp message_form(body), do: to_form(%{"body" => body}, as: "message")

  defp reply_error(:invalid_message), do: "Enter a message of 1 to 1,000 characters."
  defp reply_error(:blocked_input), do: "Describe the issue so the desk can help."

  defp reply_error(:off_topic),
    do: "I can help with your support ticket. Tell me what problem you need help with."

  defp reply_error(:offline),
    do: "Select an inference provider in Settings to use the support chat."

  defp reply_error(:scope_unavailable), do: "The desk could not check the request. Try again."

  defp reply_error(:unsafe_output),
    do: "The desk withheld a reply that could misstate the ticket status."

  defp reply_error(:output_check_unavailable),
    do: "The desk could not verify its reply. Try again."

  defp reply_error(:review_unavailable), do: "The desk could not complete tool review."

  defp reply_error(_reason),
    do: "The desk could not save a reply. Check the connection in Settings."
end
