defmodule Jido.Lab.Journeys.CodingAgent.PatchApproval.Propose do
  @moduledoc "Records the exact file revision and contents that an approval will apply."

  alias Jido.Joi
  alias Jido.Lab.Journeys.CodingAgent.Workspace

  use Jido.Action,
    name: "propose_patch",
    schema: Joi.object(%{path: Joi.string(), revision: Joi.string(), content: Joi.string()}),
    output_schema: Joi.object(%{next_state: Joi.map(), receipt: Joi.map()})

  @impl true
  def run(%{path: path, revision: revision} = patch, %{agent_state: state} = context) do
    with {:ok, %{revision: ^revision, content: original}} <-
           Workspace.agent_file(context, :read_revision, path) do
      record(state, patch, original)
    else
      {:ok, _file} -> {:error, :stale_revision}
      {:error, _} = error -> error
    end
  end

  @doc false
  def record(state, %{revision: revision} = patch, original) do
    id = Jido.Id.uuid7()
    next = put_in(state.patches[id], Map.merge(patch, %{status: :pending, original: original}))
    {:ok, %{next_state: next, receipt: %{patch_id: id, revision: revision, status: :pending}}}
  end
end

defmodule Jido.Lab.Journeys.CodingAgent.PatchApproval.Approve do
  @moduledoc "Applies a pending patch once, using the revision recorded when it was proposed."

  alias Jido.Joi
  alias Jido.Lab.Journeys.CodingAgent.Workspace

  use Jido.Action,
    name: "approve_patch",
    schema: Joi.object(%{patch_id: Joi.string(), revision: Joi.string()}),
    output_schema: Joi.object(%{next_state: Joi.map(), receipt: Joi.map()})

  @impl true
  def run(%{patch_id: id, revision: revision}, %{agent_state: state} = context) do
    case Map.fetch(state.patches, id) do
      {:ok, %{revision: ^revision, status: :pending} = patch} ->
        apply_patch(context, state, id, patch)

      {:ok, %{revision: ^revision, status: :applied, applied_revision: applied}} ->
        decision(state, id, :already_applied, applied)

      {:ok, %{revision: ^revision, status: :stale}} ->
        decision(state, id, :stale, revision)

      {:ok, _patch} ->
        {:error, :approval_revision_mismatch}

      :error ->
        {:error, :unknown_patch}
    end
  end

  defp apply_patch(context, state, id, patch) do
    replacement = {patch.revision, patch.original, patch.content}

    case Workspace.agent_file(context, :replace_text, patch.path, replacement) do
      {:ok, %{revision: revision}} ->
        applied = Map.merge(patch, %{status: :applied, applied_revision: revision})
        decision(put_in(state.patches[id], applied), id, :applied, revision)

      {:error, :conflict} ->
        decision(put_in(state.patches[id].status, :stale), id, :stale, patch.revision)

      {:error, _} = error ->
        error
    end
  end

  defp decision(state, id, status, revision),
    do: {:ok, %{next_state: state, receipt: %{patch_id: id, status: status, revision: revision}}}
end
