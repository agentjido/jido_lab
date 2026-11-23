defmodule Jido.Lab.Journeys.ResearchAndAnalysis.Repository do
  alias Jido.Realm

  def search(context, query) do
    with {:ok, %{matches: paths, truncated: false}} <-
           Realm.file(context, :repo, :search, ".", {query, 20}) do
      paths
      |> Enum.filter(&(Path.extname(&1) == ".md"))
      |> Enum.sort()
      |> Enum.reduce_while({:ok, %{matches: []}}, fn path, {:ok, result} ->
        case Realm.file(context, :repo, :read, path) do
          {:ok, %{content: text}} ->
            lines =
              for {excerpt, line} <- Enum.with_index(String.split(text, "\n"), 1),
                  String.contains?(excerpt, query) do
                %{path: path, line: line, excerpt: excerpt}
              end

            {:cont, {:ok, %{matches: result.matches ++ lines}}}

          {:error, _} = error ->
            {:halt, error}
        end
      end)
    else
      {:ok, %{truncated: true}} ->
        {:error, Jido.Error.execution_error("Guide search limit reached")}

      {:error, _} = error ->
        error
    end
  end

  def locate(context, name) do
    with {:ok, %{entries: entries}} <- Realm.file(context, :repo, :list, ".") do
      sources = for %{type: :file, path: path} <- entries, Path.extname(path) == ".ex", do: path

      sources
      |> Enum.reduce_while({:ok, []}, fn path, {:ok, matches} ->
        case Realm.file(context, :repo, :read, path) do
          {:ok, %{content: source}} ->
            {:cont, {:ok, function_locations(source, path, name) ++ matches}}

          {:error, _} = error ->
            {:halt, error}
        end
      end)
      |> case do
        {:ok, [location]} ->
          {:ok, location}

        {:ok, _} ->
          {:error, Jido.Error.execution_error("Expected one exported function", function: name)}

        {:error, _} = error ->
          error
      end
    end
  end

  defp function_locations(source, path, name) do
    for {line, number} <- Enum.with_index(String.split(source, "\n"), 1),
        [^name] <- [
          Regex.run(~r/^\s*def ([a-z_][\w!?]*)(?=\s|\(|,)/, line, capture: :all_but_first)
        ] do
      %{function: name, path: path, line: number}
    end
  end

  def usage_changes(diff) do
    diff
    |> String.split("\n")
    |> Enum.map_reduce(false, fn
      "+++ b/docs/usage.md", _ -> {nil, true}
      "diff --git " <> _, _ -> {nil, false}
      "+- " <> entry, true -> {entry, true}
      _, usage -> {nil, usage}
    end)
    |> elem(0)
    |> Enum.reject(&is_nil/1)
  end
end
