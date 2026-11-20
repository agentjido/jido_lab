defmodule JidoLabWeb.BridgeLive do
  use JidoLabWeb, :live_view

  alias JidoLabWeb.EvidenceView
  alias JidoLab.Scenarios.ChatBridge
  alias JidoLab.Scenarios.ChatBridge.Room

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       room: nil,
       monitor: nil,
       snapshot: nil,
       results: [],
       origin: "Discord",
       error: nil
     )}
  end

  @impl true
  def handle_event("bridge-start", _, %{assigns: %{room: nil}} = socket) do
    case Room.start() do
      {:ok, room} ->
        {:noreply,
         assign(socket,
           room: room,
           monitor: Process.monitor(room),
           snapshot: Room.snapshot(room),
           results: [],
           error: nil
         )}

      {:error, reason} ->
        {:noreply, failure(socket, reason)}
    end
  end

  def handle_event("bridge-stop", _, %{assigns: %{room: room}} = socket) when is_pid(room) do
    Room.stop(room)
    Process.demonitor(socket.assigns.monitor, [:flush])
    {:noreply, assign(socket, room: nil, monitor: nil, error: nil)}
  end

  def handle_event("bridge-message", %{"origin" => origin, "text" => text}, socket)
      when origin in ["Discord", "Telegram"] and is_binary(text) and byte_size(text) in 1..240 do
    with_room(socket, fn socket, room ->
      case Room.post(room, origin, text) do
        {:ok, :relayed} ->
          socket
          |> assign(snapshot: Room.snapshot(room), origin: origin, error: nil)
          |> push_event("bridge-message-sent", %{})

        {:error, reason} ->
          failure(socket, reason)
      end
    end)
  end

  def handle_event("bridge-message", _, socket),
    do: {:noreply, failure(socket, "Enter a message of up to 240 bytes.")}

  def handle_event("bridge-check", _, socket) do
    with_room(socket, fn socket, room ->
      {results, _state} =
        Enum.map_reduce(ChatBridge.steps(), %{room: room, text: "Lab check"}, fn
          {label, operation}, state when not is_nil(state) ->
            case operation.(state) do
              {:ok, next, evidence} -> {{label, :passed, evidence}, next}
              {:error, reason} -> {{label, :failed, reason}, nil}
            end

          {label, _operation}, nil ->
            {{label, :skipped, nil}, nil}
        end)

      assign(socket, results: results, snapshot: Room.snapshot(room), error: nil)
    end)
  end

  def handle_event("source", %{"file" => file} = params, socket) do
    send(socket.parent_pid, {:scenario_source, "discord-telegram-bridge", file, params["focus"]})
    {:noreply, socket}
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:DOWN, ref, :process, _, reason}, %{assigns: %{monitor: ref}} = socket) do
    {:noreply, socket |> assign(room: nil, monitor: nil) |> failure({:room_stopped, reason})}
  end

  defp with_room(%{assigns: %{room: nil}} = socket, _operation), do: {:noreply, socket}
  defp with_room(socket, operation), do: {:noreply, operation.(socket, socket.assigns.room)}

  defp failure(socket, reason) do
    assign(socket, :error, if(is_binary(reason), do: reason, else: inspect(reason, limit: 6)))
  end
end
