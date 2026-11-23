defmodule Jido.Lab.Journeys.DocumentWork.OfficeImports do
  def clean_table(text) do
    case String.split(text, "\n", trim: true) do
      ["Owner\tDue\tCount\tDone" | lines] ->
        with {:ok, rows} <- parse_lines(lines, 2, &parse_row/1), do: {:ok, %{rows: rows}}

      _ ->
        {:error, Jido.Error.execution_error("Unexpected table header")}
    end
  end

  defp parse_row(line) do
    with [owner, due, count, status] <- line |> String.split("\t") |> Enum.map(&String.trim/1),
         true <- owner != "",
         {:ok, date} <- Date.from_iso8601(due),
         {count, ""} when count >= 0 <- Integer.parse(count),
         {:ok, done} <- boolean(String.downcase(status)) do
      {:ok, %{owner: owner, due: date, count: count, done: done}}
    else
      _ -> :invalid
    end
  end

  defp boolean("yes"), do: {:ok, true}
  defp boolean("no"), do: {:ok, false}
  defp boolean(_), do: :invalid

  def normalize_calendar(text) do
    starts = for "Start: " <> timestamp <- String.split(text, "\n"), do: timestamp
    with {:ok, dates} <- parse_lines(starts, 1, &parse_date/1), do: {:ok, %{dates: dates}}
  end

  defp parse_date(text) do
    case DateTime.from_iso8601(text) do
      {:ok, date, _offset} -> {:ok, DateTime.to_iso8601(date)}
      {:error, _} -> :invalid
    end
  end

  defp parse_lines(lines, start, parse) do
    Enum.reduce_while(Enum.with_index(lines, start), {:ok, []}, fn {line, number},
                                                                   {:ok, values} ->
      case parse.(line) do
        {:ok, value} ->
          {:cont, {:ok, [value | values]}}

        :invalid ->
          {:halt, {:error, Jido.Error.execution_error("Invalid imported entry", entry: number)}}
      end
    end)
    |> case do
      {:ok, values} -> {:ok, Enum.reverse(values)}
      {:error, _} = error -> error
    end
  end
end
