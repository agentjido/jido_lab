defmodule Jido.Lab.SourceIndex.Agent do
  use Jido.Agent, name: "lab_source_indexer"

  alias Jido.Realm.Host, as: Realm

  routes do
    signal_source("/lab/source-index")

    route "lab.source_index.build", as: :build do
      action %{scope: scope},
        schema: Jido.Joi.object(%{scope: Jido.Joi.string()}),
        context: context do
        build_index(context.workspace, scope)
      end

      state(:unchanged)
      reply("lab.source_index.built", from: output())
    end
  end

  defp build_index(workspace, scope) do
    with {:ok, entries} <- Realm.list(workspace),
         paths = for(%{kind: :file, path: path} <- entries, Path.extname(path) == ".ex", do: path),
         paths = if(scope == "listing only", do: ["/listing.ex"], else: paths),
         {:ok, rows} <- index_files(workspace, paths),
         content = Enum.join(rows, "\n"),
         :ok <- Realm.write(workspace, "/module-index.txt", content) do
      {:ok, %{content: content}}
    end
  end

  defp index_files(workspace, paths) do
    Enum.reduce_while(paths, {:ok, []}, fn path, {:ok, rows} ->
      with {:ok, source} <- Realm.read(workspace, path),
           {:ok, {:defmodule, _, [{:__aliases__, _, parts}, _]}} <-
             Code.string_to_quoted(source, existing_atoms_only: true) do
        {:cont, {:ok, ["#{Enum.join(parts, ".")} #{path}" | rows]}}
      else
        result -> {:halt, {:error, {:cannot_index, path, result}}}
      end
    end)
    |> case do
      {:ok, rows} -> {:ok, Enum.reverse(rows)}
      error -> error
    end
  end
end
