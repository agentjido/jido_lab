defmodule Jido.Lab.Journeys.CodingAgent.IssueIntake do
  @moduledoc "Proposes the seeded ReqLLM fix against the current Realm file revision."

  alias Jido.AI.Reasoning.ReAct
  alias Jido.Joi
  alias Jido.Lab.Journeys.CodingAgent.PatchApproval.Propose
  alias Jido.Lab.Journeys.CodingAgent.{PatchFixture, Workspace}
  alias Jido.Realm.Tree
  alias __MODULE__.ModelFixture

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

    step "propose_issue_change",
         [request <- input(), source <- result("read_issue_source")],
         inline: [context: context] do
      propose_issue_change(request.issue.body, source, context)
    end

    step "record_issue_patch",
         [request <- input(), change <- result("propose_issue_change")],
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
         {:ok, source} <- Workspace.agent_file(context, :read_revision, path) do
      {:ok, %{path: path, revision: source.revision, before: source.content}}
    else
      false -> {:error, :issue_has_no_supported_change}
      {:error, _reason} = error -> error
    end
  end

  defp propose_issue_change(issue, %{revision: revision, before: source} = file, context) do
    selection = Map.get(context, :issue_inference, %{})

    context =
      if selection == %{},
        do: Map.put_new(context, :jido_ai_inference_client, ModelFixture),
        else: context

    schema = %{
      "type" => "object",
      "properties" => Map.new(~w(revision old_text new_text), &{&1, %{"type" => "string"}}),
      "required" => ~w(revision old_text new_text),
      "additionalProperties" => false
    }

    params =
      Map.merge(selection, %{
        input: Jason.encode!(%{issue: issue, file: file}),
        instructions:
          "Propose one text replacement in the supplied file and copy its exact revision.",
        output_schema: schema,
        tool_policy: %{requirement: :disabled},
        limits: %{model_calls: 1, retries: 0}
      })

    with {:ok,
          %{
            response: %{
              status: :completed,
              request_id: request,
              output: %{"revision" => ^revision, "old_text" => old, "new_text" => new}
            }
          }} <- Jido.Exec.run(ReAct, params, context),
         true <- old != "",
         updated = String.replace(source, old, new, global: false),
         true <- updated != source and updated == PatchFixture.apply_fix(source) do
      {:ok,
       Map.merge(file, %{
         after: updated,
         proposal_digest: Tree.revision(updated),
         model_request: request
       })}
    else
      {:error, _reason} = error -> error
      _ -> {:error, :issue_has_no_supported_change}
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

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    defp reply(%{role: :user, content: [%{text: text}]}) do
      case Jason.decode(text) do
        {:ok, %{"file" => %{"revision" => revision, "before" => source}}} ->
          if String.contains?(source, "value -> value || default") do
            {:object,
             %{
               "revision" => revision,
               "old_text" => "value -> value || default",
               "new_text" => "value -> value"
             }}
          else
            {:error, :expected_lookup_branch}
          end

        _ ->
          {:error, :expected_issue_source}
      end
    end

    defp reply(_message), do: {:error, :unexpected_model_request}
  end
end
