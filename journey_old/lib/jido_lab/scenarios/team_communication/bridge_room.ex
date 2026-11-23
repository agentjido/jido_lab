defmodule Jido.Lab.ChatBridge.Room do
  @moduledoc "Owns one isolated room with two Chat bindings and a resident Jido agent."

  use GenServer

  alias Jido.Chat.{Client, Delivery}
  alias Jido.Lab.LocalChat
  alias Jido.Lab.ChatBridge.Adapter
  alias Jido.Lab.Journeys.TeamCommunication.Agent

  @channels ["Discord", "Telegram"]
  @room "demo-room"

  def start(owner \\ self()), do: GenServer.start(__MODULE__, owner)
  def stop(room), do: GenServer.stop(room, :normal)
  def snapshot(room), do: GenServer.call(room, :snapshot)

  def post(room, origin, text, id \\ token()) when origin in @channels do
    GenServer.call(room, {:post, origin, text, id}, 15_000)
  end

  def reply_id(origin, id), do: "agent-#{String.downcase(origin)}-#{id}"

  def token, do: Integer.to_string(System.unique_integer([:positive, :monotonic]))

  @impl true
  def init(owner) do
    Process.flag(:trap_exit, true)
    owner_ref = Process.monitor(owner)
    id = "lab-chat-bridge-#{token()}"

    children =
      for channel <- @channels do
        %{id: channel, start: {Adapter, :start_link, [[]]}}
      end

    case Supervisor.start_link(children, strategy: :one_for_all, max_restarts: 0) do
      {:ok, endpoints} ->
        case Jido.Lab.Runtime.start_agent(Agent, [id: id] ++ Agent.realm_options()) do
          {:ok, agent} ->
            bindings =
              Map.new(Supervisor.which_children(endpoints), fn {channel, pid, _, _} ->
                {channel, {Client.new!(Adapter, id: "#{id}-#{String.downcase(channel)}"), pid}}
              end)

            {:ok,
             %{
               owner_ref: owner_ref,
               agent: agent,
               agent_ref: Process.monitor(agent),
               endpoints: endpoints,
               bindings: bindings,
               seen: MapSet.new(),
               chat: []
             }}

          {:error, reason} ->
            Supervisor.stop(endpoints)
            {:stop, reason}
        end

      {:error, reason} ->
        {:stop, reason}
    end
  end

  @impl true
  def handle_call(:snapshot, _from, state) do
    processes = [{"Room", self()}, {"Room agent", state.agent}]

    channels =
      for channel <- @channels do
        {_binding, pid} = state.bindings[channel]
        {channel, %{pid: pid, messages: Adapter.messages(pid)}}
      end

    {:reply, %{chat: Enum.reverse(state.chat), processes: processes, channels: channels}, state}
  end

  def handle_call({:post, origin, text, id}, _from, state) do
    key = {origin, id}

    cond do
      MapSet.member?(state.seen, key) ->
        {:reply, {:ok, :duplicate}, state}

      MapSet.size(state.seen) >= 60 ->
        {:reply, {:error, "This room has reached 60 deliveries. Start a new room."}, state}

      true ->
        case relay(state, origin, text, id) do
          {:ok, reply} ->
            chat = [
              %{origin: "Room agent", text: reply},
              %{origin: origin, text: text} | state.chat
            ]

            {:reply, {:ok, :relayed}, %{state | chat: chat, seen: MapSet.put(state.seen, key)}}

          {:error, _} = error ->
            {:reply, error, state}
        end
    end
  end

  @impl true
  def handle_info({:DOWN, ref, :process, _, _}, %{owner_ref: ref} = state),
    do: {:stop, :normal, state}

  def handle_info({:DOWN, ref, :process, _, reason}, %{agent_ref: ref} = state),
    do: {:stop, {:agent_stopped, reason}, state}

  def handle_info({:EXIT, pid, reason}, %{endpoints: pid} = state),
    do: {:stop, {:endpoints_stopped, reason}, state}

  @impl true
  def terminate(_reason, state) do
    if Process.alive?(state.agent), do: Jido.stop_agent(Jido.Lab.Runtime, state.agent)
    if Process.alive?(state.endpoints), do: Supervisor.stop(state.endpoints)
    :ok
  end

  defp relay(state, origin, text, id) do
    {incoming, _} = state.bindings[origin]
    delivery = LocalChat.message(incoming, id, text)
    target = Enum.find(@channels, &(&1 != origin))

    with {:ok, delivery} <- Delivery.new(incoming, id, [delivery]),
         {:ok, %Delivery{signals: [message]}} <- Jido.Chat.normalize(incoming, delivery),
         {:ok, reply} <- ask_agent(state.agent, origin, message.data["text"]),
         {:ok, _receipt} <- send_text(state, target, id, text),
         {:ok, _receipt} <- send_text(state, origin, reply_id(origin, id), reply),
         {:ok, _receipt} <- send_text(state, target, reply_id(origin, id), reply) do
      {:ok, reply}
    end
  end

  defp ask_agent(agent, origin, text) do
    request =
      Jido.Signal.new!("lab.bridge.message", %{origin: origin, text: text},
        source: "/jido-lab/bridge"
      )

    case Jido.AgentServer.call(agent, request) do
      {:ok, %{status: :committed, reply: %{data: %{text: reply}}}} -> {:ok, reply}
      result -> {:error, {:room_agent, result}}
    end
  end

  defp send_text(state, channel, id, text) do
    {binding, endpoint} = state.bindings[channel]

    Jido.Chat.send_text(binding, @room, text,
      request_id: id,
      options: [endpoint: endpoint],
      timeout: 2_000
    )
  end
end
