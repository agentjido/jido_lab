defmodule JidoLab.Scenarios.ChatBridge do
  use JidoLab.Scenario,
    sources: [
      "chat_bridge/room.ex",
      "chat_bridge/room_agent.ex",
      "chat_bridge/adapter.ex",
      "../local_chat.ex",
      "../../jido_lab_web/live/bridge_live.ex",
      "../../jido_lab_web/live/bridge_live.html.heex"
    ]

  alias JidoLab.Evidence
  alias JidoLab.Scenarios.ChatBridge.Room

  @impl true
  def definition do
    %{
      id: "discord-telegram-bridge",
      chapter: "Chat",
      group: "Cross-package integrations",
      title: "Discord–Telegram bridge",
      description: "Route messages both ways through Jido Chat and inspect the room agent reply.",
      packages: ["jido", "jido_chat", "jido_signal"],
      fixture: "Local Discord and Telegram endpoints",
      live_view: JidoLabWeb.BridgeLive,
      fields: [%{id: "text", label: "Check message", default: "The bridge is ready."}],
      guide: """
      Start the room and send a message from either endpoint. The other endpoint
      receives the message. The Jido room agent replies to both endpoints.
      Run the checks to verify both routes and then replay a delivery ID.
      The endpoints run in this Lab process tree. They do not connect to Discord
      or Telegram. Guided checks start and close a separate room.
      """
    }
  end

  @impl true
  def setup(%{"text" => text}) do
    with {:ok, room} <- Room.start(), do: {:ok, %{room: room, text: text}}
  end

  @impl true
  def steps do
    [
      {"Relay Discord to Telegram", &direction(&1, "Discord", "Telegram")},
      {"Relay Telegram to Discord", &direction(&1, "Telegram", "Discord")},
      {"Suppress a repeated delivery", &replay/1}
    ]
  end

  @impl true
  def commands, do: []

  @impl true
  def close(%{room: room}), do: Room.stop(room)

  defp direction(%{room: room, text: text} = state, origin, target) do
    id = Room.token()
    reply_id = Room.reply_id(origin, id)
    reply = "Received from #{origin}: #{text}"

    with {:ok, :relayed} <- Room.post(room, origin, text, id),
         snapshot = Room.snapshot(room),
         true <- received?(snapshot, target, id, text),
         false <- received?(snapshot, origin, id, text),
         true <- received?(snapshot, origin, reply_id, reply),
         true <- received?(snapshot, target, reply_id, reply) do
      {:ok, Map.put(state, :last, {origin, id}),
       %Evidence{
         summary: "#{target} received the message. Both endpoints received the agent reply.",
         values: [{"Message", text}, {"Delivery ID", id}, {"Agent reply", reply}],
         source: %{file: "room.ex", focus: "defp relay"}
       }}
    else
      result -> {:error, {:relay_check_failed, origin, target, result}}
    end
  end

  defp replay(%{room: room, text: text, last: {origin, id}} = state) do
    before = Room.snapshot(room)

    with {:ok, :duplicate} <- Room.post(room, origin, text, id),
         ^before <- Room.snapshot(room) do
      {:ok, state,
       %Evidence{
         summary: "The repeated delivery produced no new chat messages or endpoint writes.",
         values: [{"Delivery ID", id}, {"New messages", "0"}],
         source: %{file: "room.ex", focus: "MapSet.member?"}
       }}
    else
      _result -> {:error, :replay_changed_room}
    end
  end

  defp received?(snapshot, channel, id, text) do
    {_channel, %{messages: messages}} = List.keyfind(snapshot.channels, channel, 0)
    Enum.any?(messages, &match?(%{"id" => ^id, "text" => ^text}, &1))
  end
end
