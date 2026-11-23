defmodule Jido.Lab.ChatBridge do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      {"room.ex", "../../bridge_room.ex"},
      "../../bridge_adapter.ex",
      "../../../../local_chat.ex"
    ]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.Lab.Evidence
  alias Jido.Lab.ChatBridge.Room

  @impl true
  def definition do
    %{
      id: "discord-telegram-bridge",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "lab.bridge.message")
      },
      summary: "Route messages both ways through Jido Chat and inspect the room agent reply.",
      packages: ["jido", "jido_chat", "jido_signal"],
      fixture: "Local Discord and Telegram endpoints",
      live_view: Jido.Lab.Web.BridgeLive,
      fields: [%{id: "text", label: "Check message", default: "The bridge is ready."}]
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
