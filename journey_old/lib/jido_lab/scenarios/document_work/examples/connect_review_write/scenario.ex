defmodule Jido.Lab.ConnectReviewWrite do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../docs_review.ex"]

  alias Jido.Connect
  alias Jido.Lab.Journeys.DocumentWork.{Agent, DocsReview}

  alias Jidoka.UI
  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.ConnectReviewWrite.{Fixture, Review}

  @draft "draft.md"
  @diff "review.diff"

  @impl true
  def definition do
    %{
      id: "connect-review-write",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.docs_review.stage")},
      summary: "Review a Google Docs revision in UI and reject stale or changed writes.",
      packages: ~w(jido jido_connect jido_connect_google_docs jido_realm jidoka_ui),
      fixture: "Google Docs revision and write journal, local Realm, and scripted review"
    }
  end

  @impl true
  def steps, do: [{"Review a stale draft and approve the refreshed revision", &prove/1}]

  def exercise do
    Fixture.observe(fn key, root ->
      Agent.with_fixture(&review(&1, key, root), %{review: [root: root]})
    end)
  end

  defp review(worker, key, root) do
    with {:ok, initial, snapshot} <- stage_review(worker, key),
         {:error,
          %Connect.Error.AuthError{
            reason: :prepared_action_stale,
            details: %{changed: :input_hash}
          }} <-
           DocsReview.try_change(key, snapshot, "Changed text\n"),
         :ok <- Fixture.advance(key),
         {:error, %Connect.Error.ProviderError{reason: :revision_conflict}} <-
           click(worker, initial, key),
         {:ok, fresh, _} <- stage_review(worker, key),
         {:error, %UI.Error{code: :stale_region}} <-
           UI.Interaction.route(Review.click(initial), fresh),
         {:ok, %{document: saved}} <- click(worker, fresh, key),
         {:ok, view} <- UI.Renderer.Text.render(fresh, catalog: Review.catalog()) do
      {:ok,
       %{
         initial_revision: snapshot.revision,
         saved: saved,
         draft: File.read!(Path.join(root, @draft)),
         diff: File.read!(Path.join(root, @diff)),
         view: view
       }}
    else
      other -> {:error, {:unexpected_review_flow, other}}
    end
  end

  defp stage_review(worker, key) do
    case Jido.AgentServer.call(worker, Agent.stage_signal!(%{}), context: %{fixture: key}) do
      {:ok, %{status: :committed}} ->
        snapshot = Jido.AgentServer.snapshot(worker)

        with {:ok, surface} <- Review.surface(snapshot),
             do: {:ok, surface, snapshot.agent.state}

      other ->
        {:error, other}
    end
  end

  defp click(worker, review, key) do
    with {:ok, _owner, signal} <- UI.Interaction.route(Review.click(review), review) do
      case Jido.AgentServer.call(worker, signal, context: %{fixture: key}) do
        {:ok, %{status: :committed, reply: %{data: output}}} -> {:ok, output}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the refreshed draft and diff against the accepted revision and the recorded writes.",
             result,
             "The first revision was stale. The only accepted write used the refreshed review."
           ) do
      {:ok, state,
       [
         {"Initial revision", result.initial_revision},
         {"Review surface", result.view},
         {"Realm diff", result.diff},
         {"Saved revision", result.saved.revision_id},
         {"Scripted model review", review}
       ]}
    end
  end
end
