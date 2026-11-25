defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMIssueToDraft do
  alias Jido.Lab.GitFixture

  alias Jido.Lab.Journeys.CodingAgent.{
    Agent,
    DeliveryFixture,
    IssueIntake,
    PatchFixture,
    Workspace
  }

  alias Jido.Lab.Scenario.Step
  alias Jido.Signal

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../issue_intake.ex",
      "../../patch_approval.ex",
      "../../delivery.ex",
      "../../delivery_fixture.ex"
    ],
    definition: %{
      id: "req-llm-issue-to-draft",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.issue.received"},
      summary:
        "Take a seeded ReqLLM issue through approval, Realm checks, review, and one draft pull request.",
      trace: true,
      inference: :lab_settings,
      packages: ~w(jido jido_realm jido_connect_github),
      fixture:
        "Seeded GitHub issue and reviews, local Git, a memory Realm, and a captured GitHub REST request"
    }

  @old_review 713
  @current_review 714
  @host_note "# Keep this note from the repository owner.\n"

  @impl true
  def setup(_inputs) do
    advanced = @host_note <> Workspace.baseline_source()

    with {:ok, fixture} <- DeliveryFixture.start([advanced]) do
      {:ok,
       fixture
       |> Map.put(:advanced_source, advanced)
       |> Map.merge(Workspace.inference(IssueIntake.ModelFixture))}
    end
  end

  @impl true
  def steps do
    [
      issue_step("Receive the issue and propose the patch", "opened", &observe_proposed/2),
      track_step("Track the broken baseline"),
      DeliveryFixture.step("Run the baseline check", :check, &observe_failed/2),
      DeliveryFixture.step(
        "Record a review on the baseline",
        :review,
        &observe_review(&1, &2, @old_review),
        &review(&1.base, @old_review)
      ),
      DeliveryFixture.step(
        "Block publication after a failed check",
        :publish,
        &observe_blocked_baseline/2
      ),
      approve_step("Reject the approval for the older revision", &observe_stale/2),
      issue_step("Propose the fix on the current revision", "edited", &observe_proposed/2),
      approve_step("Apply the approved patch and record the commit", &observe_applied/2),
      track_step("Track the new candidate commit"),
      DeliveryFixture.step("Run the fixed check for the candidate", :check, &observe_passed/2),
      DeliveryFixture.step(
        "Reject the review for the older commit",
        :review,
        &observe_stale_review/2,
        &review(&1.base, @old_review)
      ),
      DeliveryFixture.step(
        "Approve the checked commit in review",
        :review,
        &observe_review(&1, &2, @current_review),
        &review(&1.commit, @current_review)
      ),
      DeliveryFixture.step("Publish the review-ready draft", :publish, &observe_published/2),
      DeliveryFixture.step("Replay publication", :publish, &observe_replayed/2)
    ]
  end

  @impl true
  defdelegate close(state), to: DeliveryFixture

  defp issue_step(label, action, observe) do
    %Step{
      label: label,
      signal: {"coding.issue.received", &issue_signal(&1, action)},
      call_options: &put_in(&1.call_options, [:context, :issue_inference], &1.request),
      observe: observe
    }
  end

  defp issue_signal(state, action) do
    {:ok, delivery} = DeliveryFixture.issue(action)
    data = delivery |> Map.take([:repo, :action, :issue]) |> Map.put(:task_id, state.task_id)
    Signal.new!("coding.issue.received", data, source: "/lab/connect/github")
  end

  defp track_step(label),
    do: DeliveryFixture.step(label, :track, &observe_tracked/2, &DeliveryFixture.track_input/1)

  defp review(commit, id), do: %{review: DeliveryFixture.review(commit, id)}

  defp approve_step(label, observe) do
    %Step{
      label: label,
      signal: {"coding.patch.approve", &Map.take(&1.proposal, [:patch_id, :revision])},
      observe: observe
    }
  end

  defp observe_proposed(state, %{status: :pending, task_id: task, revision: revision} = patch)
       when task == state.task_id do
    with {:ok, %{content: source, revision: ^revision}} <- Workspace.read(state, state.git.path),
         true <- patch.before == source and patch.after == PatchFixture.apply_fix(source) do
      {:ok, Map.put(state, :proposal, patch),
       [
         {"Inference", state.inference},
         {"Task ID", task},
         {"GitHub issue", patch.issue_number},
         {"Patch ID", patch.patch_id},
         {"Base revision", revision},
         {"Proposal digest", patch.proposal_digest},
         {"Model request", patch.model_request},
         {"Proposed change", PatchFixture.expected_change()}
       ]}
    else
      result -> {:error, {:unexpected_proposal_effect, result}}
    end
  end

  defp observe_proposed(_state, reply), do: {:error, {:expected_issue_proposal, reply}}

  defp observe_tracked(state, %{status: :tracked, commit: commit, revision: revision})
       when commit == state.commit do
    {:ok, state, [{"Candidate commit", commit}, {"Realm revision", revision}]}
  end

  defp observe_tracked(_state, reply), do: {:error, {:expected_tracked_candidate, reply}}

  defp observe_failed(state, %{status: :failed, commit: commit, check: check})
       when commit == state.base do
    observe_check(state, check, "Regression checks: 2/3 passed")
  end

  defp observe_failed(_state, reply), do: {:error, {:expected_failed_check, reply}}

  defp observe_passed(state, %{status: :succeeded, commit: commit, check: check})
       when commit == state.commit and check.revision == state.proposal.proposal_digest do
    observe_check(state, check, "Regression checks: 3/3 passed")
  end

  defp observe_passed(_state, reply), do: {:error, {:expected_passing_check, reply}}

  defp observe_check(state, check, result) do
    with :ok <- DeliveryFixture.checked(state, check),
         true <- check.output =~ result do
      {:ok, Map.put(state, :check, check),
       [
         {"Task ID", state.task_id},
         {"Checked commit", state.commit},
         {"Checked revision", check.revision},
         {"Realm run ID", check.id},
         {"ExUnit", result}
       ]}
    else
      observed -> {:error, {:unexpected_check, observed}}
    end
  end

  defp observe_blocked_baseline(state, %{status: :verification_required, reason: :failed_check}) do
    path = state.git.path
    advanced_source = state.advanced_source

    with [] <- DeliveryFixture.requests(state),
         {:ok, _} <- Workspace.write(state, path, advanced_source),
         {:ok, %{content: ^advanced_source} = advanced} <- Workspace.read(state, path) do
      {:ok, Map.put(state, :advanced_file, advanced),
       [
         {"Publication", "Blocked by failed check"},
         {"Connector create calls", 0},
         {"Host edit revision", advanced.revision}
       ]}
    else
      result -> {:error, {:expected_blocked_baseline, result}}
    end
  end

  defp observe_blocked_baseline(_state, reply),
    do: {:error, {:expected_blocked_publication, reply}}

  defp observe_stale(state, %{status: :stale, patch_id: id, revision: revision})
       when id == state.proposal.patch_id and revision == state.proposal.revision do
    advanced = state.advanced_file

    with {:ok, ^advanced} <- Workspace.read(state, state.git.path),
         [] <- DeliveryFixture.requests(state),
         true <- revision != advanced.revision do
      {:ok, state,
       [{"Older approval", "Rejected"}, {"Host edit", "Preserved"}, {"Connector create calls", 0}]}
    else
      result -> {:error, {:stale_approval_effect, result}}
    end
  end

  defp observe_stale(_state, reply), do: {:error, {:expected_stale_approval, reply}}

  defp observe_applied(state, %{status: :applied, patch_id: id, revision: revision})
       when id == state.proposal.patch_id and revision == state.proposal.proposal_digest do
    path = state.git.path
    expected = PatchFixture.apply_fix(state.advanced_source)

    with {:ok, files} <- Workspace.observe(state),
         %{content: ^expected, revision: ^revision} <- files[path],
         true <- Map.delete(files, path) == Map.delete(state.before, path),
         {:ok, next} <- DeliveryFixture.commit(state),
         {:ok, ^expected} <- GitFixture.read(next.git.root, next.commit, path) do
      {:ok, next,
       [
         {"Applied patch", id},
         {"Approved base revision", state.proposal.revision},
         {"Applied revision", revision},
         {"Candidate commit", next.commit}
       ]}
    else
      result -> {:error, {:unexpected_patch_effect, result}}
    end
  end

  defp observe_applied(_state, reply), do: {:error, {:expected_applied_patch, reply}}

  defp observe_review(state, %{status: :reviewed, review_id: id, commit: commit}, id)
       when commit == state.commit and
              (id == @old_review or state.check.revision == state.proposal.proposal_digest) do
    {:ok, Map.put(state, :review_id, id),
     [
       {"Task ID", state.task_id},
       {"Reviewed commit", commit},
       {"Reviewed source digest", state.check.revision},
       {"Review ID", id}
     ]}
  end

  defp observe_review(_state, reply, _id), do: {:error, {:expected_review, reply}}

  defp observe_stale_review(state, %{status: :review_mismatch, commit: commit})
       when commit == state.commit do
    case DeliveryFixture.requests(state) do
      [] -> {:ok, state, [{"Older review", "Rejected"}, {"Older review commit", state.base}]}
      requests -> {:error, {:unexpected_create_requests, requests}}
    end
  end

  defp observe_stale_review(_state, reply), do: {:error, {:expected_stale_review, reply}}

  defp observe_published(state, %{status: :published} = reply)
       when state.check.revision == state.proposal.proposal_digest do
    with {:ok, next, evidence} <- DeliveryFixture.published(state, reply, "Draft created") do
      {:ok, next, [{"Published source digest", state.proposal.proposal_digest} | evidence]}
    end
  end

  defp observe_published(_state, reply), do: {:error, {:expected_publication, reply}}

  defp observe_replayed(state, %{status: :already_published} = reply),
    do: DeliveryFixture.published(state, reply, "Returned original draft")

  defp observe_replayed(_state, reply), do: {:error, {:expected_publication_replay, reply}}
end
