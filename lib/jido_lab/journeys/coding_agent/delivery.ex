defmodule Jido.Lab.Journeys.CodingAgent.Delivery do
  alias Jido.Lab.GitFixture
  @moduledoc "Checks, reviews, and publishes an exact candidate commit."

  alias Jido.{Connect, Joi, Realm}
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.Journeys.CodingAgent.Workspace
  alias Jido.Lab.Scenario.Trace

  use Jido.Action,
    name: "deliver_coding_candidate",
    schema:
      Joi.object(%{
        operation: Joi.enum([:track, :check, :review, :publish]),
        task_id: Joi.string(),
        commit: Joi.string(),
        repo: Joi.string() |> Joi.optional(),
        issue: Joi.integer() |> Joi.optional(),
        title: Joi.string() |> Joi.optional(),
        review:
          Joi.map(%{
            id: Joi.integer() |> Joi.min(1),
            repo: Joi.string() |> Joi.min(1),
            commit_id: Joi.string() |> Joi.min(1),
            state: Joi.string() |> Joi.min(1)
          })
          |> Joi.optional()
      }),
    output_schema: Joi.object(%{next_state: Joi.map(), receipt: Joi.map()})

  @impl true
  def run(
        %{operation: :track, repo: repo, issue: issue, title: title} = input,
        %{agent_state: state, delivery_git: git} = context
      ) do
    with :ok <- require_same_issue(state, input, repo, issue),
         {:ok, file} <- current_file(context, input.commit) do
      candidate = %{
        repo: repo,
        issue: issue,
        title: title,
        commit: input.commit,
        revision: file.revision,
        head: git.head
      }

      case state.deliveries[input.task_id] do
        %{commit: commit, head: head} when commit == input.commit and head == git.head ->
          receipt(state, input, :tracked, %{revision: file.revision})

        %{commit: commit} when commit == input.commit ->
          {:error, :candidate_head_changed}

        %{pr: _} ->
          {:error, :task_already_published}

        %{pending_pr: _} ->
          {:error, :publication_in_progress}

        _ ->
          store(state, input, candidate, :tracked, %{revision: file.revision})
      end
    end
  end

  def run(%{operation: :check} = input, %{agent_state: state} = context) do
    with {:ok, candidate} <- fetch_candidate(state, input, context),
         {:ok, file} <- current_file(context, input.commit),
         result_hash = digest(file.content),
         {:ok, %{id: id, status: status, value: {_outcome, %{digest: ^result_hash} = result}}} <-
           Trace.operation(context, "Realm.exec", %{realm: :work, command: :regression}, fn ->
             Realm.exec(context, :work, {:command, :regression, %{}})
           end),
         {:ok, ^file} <- current_file(context, input.commit) do
      check = %{id: id, status: status, output: result.output, revision: file.revision}
      store(state, input, Map.put(candidate, :check, check), status, %{check: check})
    else
      {:error, _} = error -> error
      _ -> {:error, :check_did_not_match_candidate}
    end
  end

  def run(%{operation: :review, review: review} = input, %{agent_state: state} = context) do
    with {:ok, candidate} <- fetch_candidate(state, input, context),
         {:ok, _} <- current_file(context, input.commit) do
      case review do
        %{repo: repo, commit_id: commit, state: "approved", id: id}
        when repo == candidate.repo and commit == candidate.commit ->
          store(state, input, Map.put(candidate, :review_id, id), :reviewed, %{review_id: id})

        _ ->
          receipt(state, input, :review_mismatch)
      end
    end
  end

  def run(%{operation: :publish} = input, %{agent_state: state} = context) do
    with {:ok, candidate} <- fetch_candidate(state, input, context),
         {:ok, _} <- current_file(context, candidate.commit) do
      publish(state, input, candidate, context)
    end
  end

  def run(_input, _context), do: {:error, :invalid_delivery_request}

  def digest(content), do: :crypto.hash(:sha256, content) |> Base.encode16(case: :lower)

  defp current_file(%{delivery_git: git} = context, commit) do
    with {:ok, ^commit} <- GitFixture.resolve(git.root, git.head),
         {:ok, %{content: content} = file} <-
           Workspace.agent_file(context, :read_revision, git.path),
         {:ok, ^content} <- GitFixture.read(git.root, commit, git.path),
         :ok <- verify_unchanged_inputs(context, git, commit) do
      {:ok, file}
    else
      {:error, _} = error -> error
      _ -> {:error, :candidate_changed}
    end
  end

  defp verify_unchanged_inputs(context, git, commit) do
    Enum.reduce_while(git.supporting_paths, :ok, fn path, :ok ->
      with {:ok, %{content: content}} <- Workspace.agent_file(context, :read_revision, path),
           {:ok, ^content} <- GitFixture.read(git.root, commit, path) do
        {:cont, :ok}
      else
        _ -> {:halt, {:error, {:candidate_input_changed, path}}}
      end
    end)
  end

  defp fetch_candidate(state, input, %{delivery_git: %{head: head}}) do
    case Map.get(state.deliveries, input.task_id) do
      %{commit: commit, head: ^head} = candidate when commit == input.commit -> {:ok, candidate}
      %{commit: commit} when commit == input.commit -> {:error, :candidate_head_changed}
      _ -> {:error, :candidate_mismatch}
    end
  end

  defp fetch_candidate(_state, _input, _context), do: {:error, :candidate_head_changed}

  defp require_same_issue(state, input, repo, number) do
    case state.issues[input.task_id] do
      nil -> :ok
      %{repo: ^repo, number: ^number} -> :ok
      _ -> {:error, :issue_mismatch}
    end
  end

  defp patch_approved?(state, task, revision) do
    case state.issues[task] do
      nil ->
        true

      %{patch_id: id} ->
        match?(%{status: :applied, applied_revision: ^revision}, state.patches[id])
    end
  end

  defp publish(state, input, %{pr: pr}, _context),
    do: receipt(state, input, :already_published, %{pr: pr})

  defp publish(state, input, %{pending_pr: number} = candidate, context),
    do: confirm_draft(state, input, candidate, number, context)

  defp publish(state, input, %{check: %{status: :failed}}, _context),
    do: receipt(state, input, :verification_required, %{reason: :failed_check})

  defp publish(
         state,
         input,
         %{check: %{status: :succeeded, id: run}, review_id: review} = candidate,
         %{github_delivery: _} = context
       ) do
    if patch_approved?(state, input.task_id, candidate.revision) do
      create_draft(state, input, candidate, run, review, context)
    else
      receipt(state, input, :verification_required, %{reason: :patch_approval_required})
    end
  end

  defp publish(state, input, _candidate, _context),
    do: receipt(state, input, :verification_required, %{reason: :check_and_review_required})

  defp create_draft(state, input, candidate, run, review, context) do
    params = %{
      repo: candidate.repo,
      title: candidate.title,
      head: candidate.head,
      base: "main",
      draft: true,
      body: """
      Issue ##{candidate.issue}
      Task: #{input.task_id}
      Commit: #{candidate.commit}
      Realm run: #{run}
      Review: #{review}
      """
    }

    with {:ok, %{number: number}} <- invoke(context, "github.pull_request.create", params) do
      confirm_draft(state, input, Map.put(candidate, :pending_pr, number), number, context)
    end
  end

  defp confirm_draft(
         state,
         input,
         %{head: head, commit: commit, repo: repo} = candidate,
         number,
         context
       ) do
    case invoke(context, "github.pull_request.get", %{repo: repo, pull_number: number}) do
      {:ok,
       %{
         pull_request:
           %{
             number: ^number,
             state: "open",
             draft: true,
             head: %{ref: ^head, sha: ^commit, repo: %{full_name: ^repo}},
             base: %{ref: "main"}
           } = pr
       }} ->
        receipt = Map.take(pr, [:number, :url, :title, :state, :draft, :head, :base])
        confirmed = candidate |> Map.delete(:pending_pr) |> Map.put(:pr, receipt)
        store(state, input, confirmed, :published, %{pr: receipt})

      _ ->
        store(state, input, candidate, :publication_unconfirmed, %{pull_number: number})
    end
  end

  defp invoke(%{github_delivery: %{options: options, transport: transport}} = context, id, params) do
    Trace.operation(context, id, params, fn ->
      Transport.with_request_options(transport, fn ->
        Connect.invoke(Connect.GitHub, id, params, options)
      end)
    end)
  end

  defp invoke(_context, _id, _params), do: {:error, :github_delivery_unavailable}

  defp store(state, input, candidate, status, details) do
    receipt(put_in(state.deliveries[input.task_id], candidate), input, status, details)
  end

  defp receipt(state, input, status, details \\ %{}) do
    receipt = Map.merge(%{task_id: input.task_id, commit: input.commit, status: status}, details)
    {:ok, %{next_state: state, receipt: receipt}}
  end
end
