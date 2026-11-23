defmodule Jido.Lab.EveTemplates.EveContentfulAgentTemplate do
  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../contentful.ex", "../../contentful_connector.ex"]

  alias Jido.Connect.Error.ProviderError
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias __MODULE__.{Fixture}
  alias Jido.Lab.Journeys.ContentPublishing.Agent

  @impl true
  def definition do
    %{
      id: "eve-contentful-agent-template",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.cms.stage")
      },
      summary:
        "Publish one scheduled Contentful revision after the assigned editor approves it in Slack.",
      packages: ~w(jido jido_chat jido_connect),
      fixture: "Slack approval fixtures, a Contentful HTTP plug, and a test clock",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-contentful-agent-template"
    }
  end

  @impl true
  def steps,
    do: [{"Reject stale approvals and publish the reviewed version at the due time", &prove/1}]

  def exercise(mode \\ :scheduled) do
    Fixture.observe(fn store ->
      context = %{store: store, connection_opts: Fixture.options(store)}
      Runtime.with_agent(Agent, &run(&1, context, mode))
    end)
  end

  defp run(agent, context, mode) do
    editor = Fixture.editor()
    due = Fixture.due()
    store = context.store

    with {:ok, initial} <- call(agent, Agent.stage_signal!(%{}), context),
         :ok <- Fixture.advance(store),
         {:ok, %{status: :stale_version}} <- approve(agent, initial, editor, context),
         {:ok, current} <- call(agent, Agent.stage_signal!(%{}), context),
         {:ok, %{status: :stale_approval}} <- approve(agent, initial, editor, context),
         {:ok, %{status: :unauthorized}} <- approve(agent, current, "UWRITER", context),
         {:ok, %{status: :pending_approval}} <- tick(agent, due, context),
         %{attempts: [], published: []} <- Fixture.evidence(store),
         {:ok, %{status: :approved}} <- approve(agent, current, editor, context),
         {:ok, %{status: :before_due}} <- tick(agent, DateTime.add(due, -1, :second), context),
         %{attempts: [], published: []} <- Fixture.evidence(store),
         {:ok, outcome} <- finish(agent, due, context, mode) do
      {:ok,
       Map.merge(%{initial: initial, current: current, outcome: outcome}, Fixture.evidence(store))}
    else
      other -> {:error, {:unexpected_publication_run, other}}
    end
  end

  defp finish(agent, due, context, :scheduled) do
    signal = Agent.tick_signal!(%{now: due})

    with {:ok, %{status: :published, publication: publication}} <- call(agent, signal, context),
         {:ok, %{status: :replay}} <- call(agent, signal, context) do
      {:ok, publication}
    end
  end

  defp finish(agent, due, context, :provider_race) do
    with :ok <- Fixture.advance(context.store),
         {:error, %ProviderError{status: 409, reason: :version_conflict}} <-
           tick(agent, due, context) do
      {:ok, :version_conflict}
    else
      other -> {:error, {:expected_provider_conflict, other}}
    end
  end

  defp tick(agent, now, context), do: call(agent, Agent.tick_signal!(%{now: now}), context)

  defp approve(agent, review, actor, context) do
    with {:ok, %{signals: [signal]}} <- Fixture.approve(actor, review.id),
         do: call(agent, signal, context)
  end

  defp call(agent, signal, context) do
    case Jido.AgentServer.call(agent, signal, context: context) do
      {:ok, %{status: :committed, reply: %{data: data}}} -> {:ok, data}
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      {:error, _reason} = error -> error
    end
  end

  defp prove(state) do
    with {:ok, %{initial: initial, current: current, published: [record]}} <- exercise(),
         {:ok, summary} <-
           ScriptedReview.run(
             "Check the reviewed revision, editor, and publication count.",
             %{old: initial.version, reviewed: current.version, publication: record, count: 1},
             "One publication matches the reviewed revision and names the assigned editor."
           ) do
      {:ok, state,
       [
         {"Stale and unauthorized approvals", "0 publication requests"},
         {"Scheduled release", DateTime.to_iso8601(current.due)},
         {"Published entry",
          "#{record.title} · revision #{record.version} · editor #{record.editor}"},
         {"Publication requests", "1 after replay"},
         {"Scripted model review", summary}
       ]}
    else
      other -> {:error, {:unexpected_publication_evidence, other}}
    end
  end
end
