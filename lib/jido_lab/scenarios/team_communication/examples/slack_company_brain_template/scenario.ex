defmodule Jido.Lab.EveTemplates.SlackCompanyBrainTemplate do
  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../release_brief.ex", "../../news_radar.ex"]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.Chat
  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.{Fixture, NewsRadar}

  @due ~U[2026-11-23 13:00:00Z]
  @archive "release-2026-11-23.md"

  @impl true
  def definition do
    %{
      id: "slack-company-brain-template",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "lab.release_brief.tick")
      },
      summary: "Deliver a cited release brief and catch up on news alerts after a clock jump.",
      packages:
        ~w(jido jido_chat jido_connect jido_connect_github jido_connect_google_docs jido_realm),
      fixture: "Test clock, fixture Slack, GitHub and Docs clients, and scripted evidence review",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/slack-company-brain-template"
    }
  end

  @impl true
  def steps do
    [
      {"Schedule the report, revoke one source, and replay the due event", &prove/1},
      {"Jump the news radar clock and check for missed and duplicate alerts", &NewsRadar.prove/1}
    ]
  end

  def exercise do
    Fixture.observe(fn key, root ->
      JourneyAgent.with_fixture(&run_brief(&1, key, root),
        bindings: %{brief: [root: root]}
      )
    end)
  end

  defp run_brief(agent, key, root) do
    early = JourneyAgent.tick_brief_signal!(%{now: DateTime.add(@due, -1, :second)})
    due = JourneyAgent.tick_brief_signal!(%{now: @due})
    client = Fixture.slack(key)

    with :ok <- receive_request(agent, client, "U1", "C1", "1700000000.000001"),
         :ok <- call(agent, early, %{fixture: key}),
         [] <- Fixture.calls(key),
         {:ok, []} <- File.ls(root),
         :ok <- Fixture.revoke(key),
         :ok <- receive_request(agent, client, "U2", "C2", "1700000000.000015"),
         :ok <- call(agent, due, %{fixture: key}),
         :ok <- call(agent, due, %{fixture: key}),
         {:ok, paths} <- File.ls(root),
         {:ok, archive} <- File.read(Path.join(root, @archive)) do
      {:ok, %{paths: paths, archive: archive, calls: Fixture.calls(key)}}
    else
      other -> {:error, {:unexpected_brief_run, other}}
    end
  end

  defp receive_request(agent, client, actor, room, thread) do
    with {:ok, %{signals: [message]}} <-
           Chat.normalize(client, Fixture.request(actor, room, thread)),
         do: call(agent, message, %{chat_example: :brief})
  end

  defp call(agent, signal, context) do
    case Jido.AgentServer.call(agent, signal, context: context) do
      {:ok, %{status: :committed}} -> :ok
      other -> {:error, other}
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the Slack and Realm copies match and cite only the authorized revision.",
             result,
             "One brief went to the original Slack thread. It cites the source still available at delivery."
           ) do
      {:ok, state,
       [
         {"Archived brief", result.archive},
         {"Recorded effects", Jason.encode!(result.calls)},
         {"Scripted model review", review}
       ]}
    end
  end
end
