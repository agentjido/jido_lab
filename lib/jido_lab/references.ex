defmodule JidoLab.References do
  @moduledoc "Archived source snapshots bundled with the lab for inspection."

  @external_resource manifest = Path.expand("../../priv/references/index.json", __DIR__)
  @entries manifest |> File.read!() |> Jason.decode!()

  def all do
    Enum.map(@entries, fn entry ->
      %{
        id: entry["id"],
        title: entry["title"],
        chapter: entry["chapter"],
        group: entry["group"],
        description: entry["description"],
        kind: :reference,
        successor: entry["successor"],
        coverage: entry["coverage"],
        fields: [],
        files: Enum.map(entry["files"], &{&1, file(entry["id"], &1)}),
        guide:
          "Archived source from `~/Source/#{entry["origin"]}`. This preview uses the original APIs."
      }
    end)
  end

  defp file(id, name), do: {:archive, Path.join(id, name)}
end
