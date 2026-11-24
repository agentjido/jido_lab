defmodule Jido.Lab.Journeys.CodingAgent.IssueIntake do
  @moduledoc "Proposes the seeded ReqLLM fix against the current Realm file revision."

  alias Jido.Joi
  alias Jido.Lab.Journeys.CodingAgent.PatchApproval.Propose
  alias Jido.Lab.Journeys.CodingAgent.{PatchFixture, Workspace}

  use Jido.Flow,
    name: "propose_seeded_issue_fix",
    schema:
      Joi.object(%{
        task_id: Joi.string(),
        repo: Joi.string(),
        action: Joi.enum(["opened", "edited"]),
        issue: Joi.object(%{number: Joi.integer(), body: Joi.string(), title: Joi.string()})
      }),
    output_schema: Joi.object(%{next_state: Joi.map(), receipt: Joi.map()})

  flow do
    step "read_issue_source", request <- input(), inline: [context: context] do
      read_issue_source(request, context)
    end

    step "record_issue_patch",
         [request <- input(), change <- result("read_issue_source")],
         inline: [context: context] do
      record_issue_patch(context.agent_state, request, change)
    end

    output(result("record_issue_patch"))
  end

  defp read_issue_source(%{task_id: task, repo: repo, issue: issue}, context) do
    state = context.agent_state
    path = Workspace.target()

    with :ok <- validate_binding(state.issues[task], repo, issue.number),
         :ok <- validate_repository(Map.get(state, :issue_repository), repo),
         true <- issue.body == PatchFixture.issue(),
         {:ok, source} <- Workspace.agent_file(context, :read_revision, path),
         updated = PatchFixture.apply_fix(source.content),
         true <- updated != source.content do
      {:ok, %{path: path, revision: source.revision, before: source.content, after: updated}}
    else
      false -> {:error, :issue_has_no_supported_change}
      {:error, _reason} = error -> error
    end
  end

  defp validate_binding(nil, _repo, _number), do: :ok
  defp validate_binding(%{repo: repo, number: number}, repo, number), do: :ok
  defp validate_binding(_saved, _repo, _number), do: {:error, :task_issue_conflict}

  defp validate_repository(repo, repo), do: :ok
  defp validate_repository(_configured, _incoming), do: {:error, :issue_repository_mismatch}

  defp record_issue_patch(state, request, change) do
    %{task_id: task, repo: repo, issue: %{number: number, title: title}} = request
    %{path: path, revision: revision, before: original, after: content} = change
    patch = %{path: path, revision: revision, content: content}

    with {:ok, %{next_state: next, receipt: proposal}} <- propose(state, task, patch, original) do
      issue = %{repo: repo, number: number, title: title, patch_id: proposal.patch_id}
      receipt = proposal |> Map.merge(change) |> Map.merge(%{task_id: task, issue_number: number})
      {:ok, %{next_state: put_in(next.issues[task], issue), receipt: receipt}}
    end
  end

  defp propose(state, task, %{revision: revision, content: content} = patch, original) do
    with %{patch_id: old_id} <- state.issues[task],
         %{status: :pending, revision: ^revision, content: ^content} <- state.patches[old_id] do
      {:ok,
       %{next_state: state, receipt: %{patch_id: old_id, revision: revision, status: :pending}}}
    else
      _ -> Propose.record(state, patch, original)
    end
  end
end
