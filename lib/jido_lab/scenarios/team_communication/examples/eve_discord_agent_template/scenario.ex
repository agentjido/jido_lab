defmodule Jido.Lab.EveTemplates.EveDiscordAgentTemplate do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../discord_recap.ex"]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.Chat
  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.EveTemplates.EveDiscordAgentTemplate.Transport

  @thread "222"
  @facts [
    {"1001", "Decision: Ship on Tuesday", @thread},
    {"1002", "Decision: Lee owns review", @thread},
    {"1003", "Open: Who checks the handover?", @thread},
    {"1004", "Thanks all", @thread},
    {"1005", "Decision: Replace the test server", "333"}
  ]

  @impl true
  def definition do
    %{
      id: "eve-discord-agent-template",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "jido.chat.message.received")
      },
      summary: "Reply to a Discord mention with cited decisions from its thread.",
      packages: ~w(jido jido_chat),
      fixture: "Discord gateway payloads, local REST transport, and scripted evidence review",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-discord-agent-template"
    }
  end

  @impl true
  def steps, do: [{"Wait for the mention and recap the thread", &prove/1}]

  def exercise do
    mention = Integer.to_string(System.unique_integer([:positive, :monotonic]))

    Transport.observe(fn ->
      JourneyAgent.with_fixture(&exercise_thread(&1, mention))
    end)
  end

  defp exercise_thread(agent, mention) do
    [%{client: client}] = Chat.Plugin.connections(agent)
    request = raw_message(mention, "<@700> recap", @thread, [%{"id" => "700"}])

    with :ok <- send_history(agent, client),
         :ok <- expect_quiet(),
         {:ok, %{status: :committed}} <- ingest(agent, client, request),
         {:ok, path, payload} <- await_reply(),
         {:ok, %{status: :committed}} <- ingest(agent, client, request),
         :ok <- expect_quiet(),
         %{agent: %{state: %{deliveries: 1}}} <- Jido.AgentServer.snapshot(agent) do
      {:ok, %{path: path, payload: payload, mention: mention}}
    else
      other -> {:error, {:unexpected_discord_recap_result, other}}
    end
  end

  defp send_history(agent, client) do
    Enum.reduce_while(@facts, :ok, fn {id, text, thread}, :ok ->
      case ingest(agent, client, raw_message(id, text, thread, [])) do
        {:ok, %{status: :committed}} -> {:cont, :ok}
        error -> {:halt, {:error, {:history_rejected, error}}}
      end
    end)
  end

  defp raw_message(id, text, thread, mentions) do
    {:MESSAGE_CREATE,
     %{
       "id" => id,
       "channel_id" => thread,
       "parent_id" => "111",
       "guild_id" => "444",
       "content" => text,
       "author" => %{"id" => "500", "username" => "Lab author"},
       "mentions" => mentions
     }}
  end

  defp ingest(agent, client, raw) do
    with {:ok, %{signals: [message]}} <- Chat.normalize(client, raw) do
      Chat.Plugin.ingest(agent, :discord, message)
    end
  end

  defp await_reply do
    receive do
      {Transport, path, payload} -> {:ok, path, payload}
    after
      2_000 -> {:error, :discord_reply_missing}
    end
  end

  defp expect_quiet do
    receive do
      {Transport, path, payload} -> {:error, {:unexpected_discord_reply, path, payload}}
    after
      70 -> :ok
    end
  end

  defp prove(state) do
    with {:ok, evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Confirm there is one thread reply with two cited decisions and the cited open question.",
             evidence,
             "The reply cites the three source messages from its thread."
           ) do
      {:ok, state,
       [
         {"Discord route", evidence.path},
         {"Reply to", evidence.payload["message_reference"]["message_id"]},
         {"Recap", evidence.payload["content"]},
         {"Scripted model review", review}
       ]}
    end
  end
end
