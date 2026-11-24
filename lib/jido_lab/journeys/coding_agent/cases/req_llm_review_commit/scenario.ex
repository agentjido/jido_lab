defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMReviewCommit do
  alias Jido.Lab.GitFixture
  alias Jido.Connect.GitHub.Webhook
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step
  alias Jido.Signal

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../review_feedback.ex", "../../workspace.ex"],
    definition: %{
      id: "req-llm-review-commit",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.review.comment"},
      summary: "Process GitHub review feedback only when its comment names the current commit.",
      packages: ~w(jido jido_connect_github jido_realm),
      fixture: "Local Git history, two seeded GitHub review comments, and a memory Realm"
    }

  @repo "lab/req_llm"
  @pr 37
  @feedback "Keep the existing one-line atom-key fix and explain why false is valid."
  @old_text "value -> value"
  @new_text "value -> value # Preserve false for atom keys"

  @impl true
  def setup(_inputs) do
    with {:ok, workspace} <- Workspace.start() do
      case prepare(workspace) do
        {:ok, _} = ready ->
          ready

        {:error, _} = error ->
          Workspace.close(workspace)
          error
      end
    end
  end

  defp prepare(workspace) do
    path = Workspace.target()
    source = workspace.before[path].content

    with {:ok, root, old} <- GitFixture.start(%{path => source}) do
      case seed_candidate(workspace, root, old, path, PatchFixture.apply_fix(source)) do
        {:ok, _} = ready ->
          ready

        {:error, _} = error ->
          GitFixture.close(root)
          error
      end
    end
  end

  defp seed_candidate(workspace, root, old, path, fixed) do
    with {:ok, head} <- GitFixture.commit(root, %{path => fixed}, "Fix atom-key false lookup"),
         {:ok, _} <- Workspace.write(workspace, path, fixed),
         {:ok, file} <- Workspace.read(workspace, path),
         {:ok, invalid} <- review_signal(123, head, 500),
         {:ok, stale} <- review_signal(old, head, 501),
         {:ok, current} <- review_signal(head, head, 502) do
      candidate = %{
        repo: @repo,
        pull_request_number: @pr,
        commit: head,
        path: path,
        revision: file.revision,
        feedback: @feedback,
        old_text: @old_text,
        new_text: @new_text
      }

      {:ok,
       Map.merge(workspace, %{
         git: root,
         candidate: candidate,
         file: file,
         invalid: invalid,
         stale: stale,
         current: current
       })}
    end
  end

  defp review_signal(commit, head, id) do
    payload = %{
      "action" => "created",
      "repository" => %{"full_name" => @repo},
      "pull_request" => %{"number" => @pr, "head" => %{"sha" => head}},
      "comment" => %{
        "id" => id,
        "commit_id" => commit,
        "path" => Workspace.target(),
        "body" => @feedback
      }
    }

    with {:ok, input} <- Webhook.normalize_signal("pull_request_review_comment", payload) do
      data = Map.take(input, [:action, :repo, :pull_request_number, :comment_id, :comment])
      Signal.new("coding.review.comment", data, source: "/lab/connect/github")
    end
  end

  @impl true
  def steps do
    [
      %Step{
        review_step("Reject feedback with an invalid commit", :invalid, fn _, _ ->
          {:error, :invalid_review_was_accepted}
        end)
        | observe_error: &observe_invalid/2
      },
      review_step("Deliver feedback on the older commit", :stale, &observe_stale/2),
      review_step("Deliver feedback on the current commit", :current, &observe_applied/2)
    ]
  end

  defp observe_invalid(state, error) do
    file = state.file

    with %Jido.Error.ValidationError{message: message} <- error,
         true <- String.contains?(message, "comment.commit_id"),
         {:ok, ^file} <- Workspace.read(state, state.candidate.path) do
      {:ok, state, [{"Invalid commit", "Rejected"}, {"Realm writes", 0}]}
    else
      result -> {:error, {:unexpected_invalid_review_result, result}}
    end
  end

  defp review_step(label, key, observe) do
    %Step{
      label: label,
      signal: {"coding.review.comment", &Map.fetch!(&1, key)},
      call_options: &[context: %{review_candidate: &1.candidate}],
      observe: observe
    }
  end

  @impl true
  def close(state) do
    try do
      Workspace.close(state)
    after
      GitFixture.close(state.git)
    end
  end

  defp observe_stale(state, %{status: :stale, comment_id: 501, commit: commit}) do
    file = state.file

    with {:ok, ^file} <- Workspace.read(state, state.candidate.path),
         true <- commit == state.stale.data.comment.commit_id and commit != state.candidate.commit do
      {:ok, state,
       [
         {"Comment commit", commit},
         {"Current commit", state.candidate.commit},
         {"Realm writes", 0}
       ]}
    else
      result -> {:error, {:stale_comment_effect, result}}
    end
  end

  defp observe_stale(_state, reply), do: {:error, {:expected_stale_feedback, reply}}

  defp observe_applied(state, %{
         status: :applied,
         comment_id: 502,
         commit: commit,
         revision: revision
       }) do
    path = state.candidate.path
    expected = String.replace(state.file.content, @old_text, @new_text, global: false)

    with {:ok, ^commit} <- GitFixture.resolve(state.git, "candidate"),
         {:ok, %{revision: ^revision, content: ^expected}} <- Workspace.read(state, path),
         true <- revision != state.file.revision do
      {:ok, state,
       [
         {"Comment commit", commit},
         {"Realm writes", 1},
         {"Changed file", path},
         {"New revision", revision}
       ]}
    else
      result -> {:error, {:unexpected_feedback_effect, result}}
    end
  end

  defp observe_applied(_state, reply), do: {:error, {:expected_current_feedback, reply}}
end
