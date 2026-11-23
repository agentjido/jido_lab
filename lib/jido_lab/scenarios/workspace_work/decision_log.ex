defmodule Jido.Lab.Journeys.WorkspaceWork.DecisionLog do
  alias Jido.Realm

  def write_log(context) do
    with {:ok, _paths, decisions} <- read_decisions(context),
         text = Enum.sort(decisions) |> Enum.map_join("\n", &format_decision/1),
         {:ok, _} <- Realm.file(context, :notes, :create, "decisions.md", text) do
      {:ok, %{text: text}}
    end
  end

  def read_decisions(context) do
    with {:ok, %{entries: entries}} <- Realm.file(context, :notes, :list, "."),
         paths =
           for(
             %{type: :file, path: path} <- entries,
             Regex.match?(~r/^\d+\.txt$/, path),
             do: path
           ),
         paths = Enum.sort_by(paths, &{String.to_integer(Path.rootname(&1)), &1}),
         {:ok, decisions} <- read_notes(context, paths) do
      {:ok, paths, decisions}
    end
  end

  defp read_notes(context, paths) do
    Enum.reduce_while(paths, {:ok, %{}}, fn path, {:ok, decisions} ->
      with {:ok, %{content: text}} <- Realm.file(context, :notes, :read, path),
           {:ok, decisions} <- parse_note(text, path, decisions) do
        {:cont, {:ok, decisions}}
      else
        error -> {:halt, error}
      end
    end)
  end

  defp parse_note(text, path, decisions) do
    text
    |> String.split("\n", trim: true)
    |> Enum.reduce_while({:ok, decisions}, fn line, {:ok, acc} ->
      case String.split(line, "=", parts: 2) do
        [topic, decision] when topic != "" and decision != "" ->
          {:cont, {:ok, Map.put(acc, topic, {decision, path})}}

        _ ->
          {:halt, {:error, Jido.Error.execution_error("Expected topic=value", note: path)}}
      end
    end)
  end

  defp format_decision({topic, {value, path}}), do: "#{topic}: #{value} (#{path})"
end
