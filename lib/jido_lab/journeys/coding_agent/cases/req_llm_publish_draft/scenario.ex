defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMPublishDraft do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, DeliveryFixture, PatchFixture, Workspace}

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../delivery.ex", "../../delivery_fixture.ex"],
    definition: %{
      id: "req-llm-publish-draft",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.delivery"},
      summary: "Verify a commit, submit its review, and capture one GitHub draft pull request.",
      packages: ~w(jido jido_realm jido_connect_github),
      fixture: "Local Git, a fixed ExUnit check in Realm, and a captured GitHub REST request"
    }

  @review_id 281

  @impl true
  def setup(_inputs) do
    with {:ok, fixture} <- DeliveryFixture.start() do
      path = fixture.git.path
      fixed = PatchFixture.apply_fix(fixture.before[path].content)

      result =
        with {:ok, _} <- Workspace.write(fixture, path, fixed),
             do: DeliveryFixture.commit(fixture)

      case result do
        {:ok, _} = ready ->
          ready

        {:error, _} = error ->
          DeliveryFixture.close(fixture)
          error
      end
    end
  end

  @impl true
  def steps do
    [
      DeliveryFixture.step(
        "Track the candidate commit",
        :track,
        &tracked/2,
        &DeliveryFixture.track_input/1
      ),
      DeliveryFixture.step("Run the fixed ExUnit check in Realm", :check, &checked/2),
      DeliveryFixture.step("Reject publication before review", :publish, &rejected/2),
      DeliveryFixture.step("Record the review for this commit", :review, &reviewed/2, &review/1),
      DeliveryFixture.step("Publish a draft pull request", :publish, &published/2),
      DeliveryFixture.step("Replay the publication request", :publish, &replayed/2)
    ]
  end

  @impl true
  defdelegate close(state), to: DeliveryFixture

  defp review(state), do: %{review: DeliveryFixture.review(state.commit, @review_id)}

  defp tracked(state, %{status: :tracked, commit: commit, revision: revision})
       when commit == state.commit do
    {:ok, state, [{"Candidate commit", commit}, {"Realm revision", revision}]}
  end

  defp tracked(_state, reply), do: {:error, {:expected_tracked_candidate, reply}}

  defp checked(state, %{status: :succeeded, check: check, commit: commit})
       when commit == state.commit do
    with :ok <- DeliveryFixture.checked(state, check),
         true <- check.output =~ "Regression checks: 3/3 passed" do
      {:ok, Map.put(state, :check, check),
       [{"Realm run ID", check.id}, {"Checked commit", commit}, {"ExUnit", check.output}]}
    else
      result -> {:error, {:unexpected_check_outcome, result}}
    end
  end

  defp checked(_state, reply), do: {:error, {:expected_passing_check, reply}}

  defp rejected(state, %{status: :verification_required}) do
    case DeliveryFixture.requests(state) do
      [] -> {:ok, state, [{"Publication", "Review required"}, {"Connector create calls", 0}]}
      requests -> {:error, {:unexpected_create_requests, requests}}
    end
  end

  defp rejected(_state, reply), do: {:error, {:expected_publication_rejection, reply}}

  defp reviewed(state, %{status: :reviewed, review_id: @review_id, commit: commit})
       when commit == state.commit do
    {:ok, Map.put(state, :review_id, @review_id),
     [{"Reviewed commit", commit}, {"Review ID", @review_id}]}
  end

  defp reviewed(_state, reply), do: {:error, {:expected_review, reply}}

  defp published(state, %{status: :published} = reply),
    do: DeliveryFixture.published(state, reply, "Draft created")

  defp published(_state, reply), do: {:error, {:expected_publication, reply}}

  defp replayed(state, %{status: :already_published} = reply),
    do: DeliveryFixture.published(state, reply, "Returned original draft")

  defp replayed(_state, reply), do: {:error, {:expected_publication_replay, reply}}
end
