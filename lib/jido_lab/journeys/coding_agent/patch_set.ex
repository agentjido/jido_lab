defmodule Jido.Lab.Journeys.CodingAgent.PatchSet do
  @moduledoc "Applies a set of file edits and compensates for a partial write."

  alias Jido.Joi
  alias Jido.Realm
  alias Jido.Realm.Host.Schemas

  use Jido.Action,
    name: "apply_patch_set",
    description: "Apply a coordinated multi-file edit using the exact revision of each file.",
    schema:
      Joi.object(%{
        edits:
          Joi.list(
            Joi.object(%{
              path: Joi.string(),
              revision: Joi.string(),
              content: Joi.string() |> Joi.min(1)
            })
          )
          |> Joi.min(1)
          |> Joi.max(16)
      })

  @impl true
  def run(%{edits: edits}, context) do
    paths = Enum.map(edits, & &1.path)

    cond do
      Enum.any?(paths, &(not Schemas.relative_path?(&1) or &1 == ".")) ->
        {:error, :invalid_patch_path}

      paths != Enum.uniq(paths) ->
        {:error, :duplicate_patch_path}

      true ->
        apply_edits(edits, context, [])
    end
  end

  defp apply_edits([], _context, applied) do
    {:ok, %{status: :applied, paths: applied |> Enum.map(& &1.path) |> Enum.reverse()}}
  end

  defp apply_edits([edit | rest], context, applied) do
    revision = edit.revision

    with {:ok, %{content: original, revision: ^revision}} <-
           Realm.file(context, :work, :read_revision, edit.path),
         {:ok, %{revision: written}} <-
           replace(context, edit.path, revision, original, edit.content) do
      undo = %{path: edit.path, original: original, written: edit.content, revision: written}
      apply_edits(rest, context, [undo | applied])
    else
      {:ok, _file} -> rollback(context, applied, edit.path, :conflict)
      {:error, reason} -> rollback(context, applied, edit.path, reason)
    end
  end

  defp rollback(context, applied, path, reason) do
    {restored, failed} =
      Enum.split_with(applied, fn edit ->
        match?(
          {:ok, _},
          replace(context, edit.path, edit.revision, edit.written, edit.original)
        )
      end)

    {:ok,
     %{
       status: if(failed == [], do: :rolled_back, else: :rollback_conflict),
       path: path,
       reason: inspect(reason),
       restored: Enum.map(restored, & &1.path),
       unresolved: Enum.map(failed, & &1.path)
     }}
  end

  defp replace(context, path, revision, old, new),
    do: Realm.file(context, :work, :replace_text, path, {revision, old, new})
end
