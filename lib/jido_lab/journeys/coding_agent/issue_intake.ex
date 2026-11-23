defmodule Jido.Lab.Journeys.CodingAgent.IssueIntake do
  @moduledoc "Proposes the seeded ReqLLM fix against the current Realm file revision."

  alias Jido.Joi
  alias Jido.Lab.Journeys.CodingAgent.PatchApproval.Propose
  alias Jido.Lab.Journeys.CodingAgent.{PatchFixture, Workspace}

  use Jido.Action,
    name: "propose_seeded_issue_fix",
    schema:
      Joi.object(%{
        task_id: Joi.string(),
        repo: Joi.string(),
        action: Joi.enum(["opened", "edited"]),
        issue: Joi.map()
      }),
    output_schema: Joi.object(%{next_state: Joi.map(), receipt: Joi.map()})

  @impl true
  def run(
        %{task_id: task, repo: repo, issue: %{number: number, body: body, title: title}},
        %{agent_state: state} = context
      ) do
    path = Workspace.target()

    with true <- body == PatchFixture.issue(),
         {:ok, source} <- Workspace.agent_file(context, :read_revision, path),
         updated = PatchFixture.apply_fix(source.content),
         true <- updated != source.content,
         {:ok, %{next_state: next, receipt: patch}} <-
           propose(state, context, task, path, source.revision, updated) do
      issue = %{repo: repo, number: number, title: title, patch_id: patch.patch_id}

      receipt =
        Map.merge(patch, %{
          task_id: task,
          issue_number: number,
          path: path,
          before: source.content,
          after: updated
        })

      {:ok, %{next_state: put_in(next.issues[task], issue), receipt: receipt}}
    else
      false -> {:error, :issue_has_no_supported_change}
      {:error, _reason} = error -> error
    end
  end

  def run(_input, _context), do: {:error, :unsupported_issue}

  defp propose(state, context, task, path, revision, content) do
    with %{patch_id: old_id} <- state.issues[task],
         %{status: :pending, revision: ^revision, content: ^content} <- state.patches[old_id] do
      {:ok,
       %{next_state: state, receipt: %{patch_id: old_id, revision: revision, status: :pending}}}
    else
      _ -> Propose.run(%{path: path, revision: revision, content: content}, context)
    end
  end
end
