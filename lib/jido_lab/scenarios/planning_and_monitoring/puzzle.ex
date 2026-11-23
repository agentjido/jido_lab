defmodule Jido.Lab.NonogramSolver.Puzzle do
  def solve(%{rows: rows, columns: columns}) do
    row_choices = Enum.map(rows, &patterns(length(columns), &1))
    column_choices = Enum.map(columns, &patterns(length(rows), &1))

    case assemble(row_choices, column_choices) do
      nil -> %{status: :unsatisfiable}
      grid -> %{status: :solved, grid: Enum.map(grid, &List.to_string/1)}
    end
  end

  def grade(%{rows: rows, columns: columns}, grid) do
    width = length(columns)
    cells = Enum.map(grid, &String.to_charlist/1)

    cond do
      length(cells) != length(rows) or not Enum.all?(cells, &valid_line?(&1, width)) ->
        {:error, :invalid_grid}

      Enum.map(cells, &runs/1) != rows ->
        {:error, :row_clues}

      Enum.map(Enum.zip(cells), &runs(Tuple.to_list(&1))) != columns ->
        {:error, :column_clues}

      true ->
        {:ok, %{rows: length(rows), columns: width}}
    end
  end

  defp valid_line?(cells, width) do
    length(cells) == width and Enum.all?(cells, &(&1 in [?#, ?.]))
  end

  defp runs(cells) do
    for [?# | _] = run <- Enum.chunk_by(cells, & &1), do: length(run)
  end

  defp patterns(width, []), do: [List.duplicate(?., width)]

  defp patterns(width, [run | remaining] = clues) do
    extra_cells = width - Enum.sum(clues) - length(remaining)

    if extra_cells < 0 do
      []
    else
      block = List.duplicate(?#, run)
      separator = if remaining == [], do: [], else: [?.]

      for leading <- 0..extra_cells,
          tail <- patterns(width - leading - run - length(separator), remaining) do
        List.duplicate(?., leading) ++ block ++ separator ++ tail
      end
    end
  end

  defp assemble([], _column_choices), do: []

  defp assemble([choices | remaining], column_choices) do
    Enum.find_value(choices, fn row ->
      reduced =
        Enum.zip_with(row, column_choices, fn cell, patterns ->
          for [^cell | tail] <- patterns, do: tail
        end)

      with false <- Enum.any?(reduced, &(&1 == [])),
           tail when is_list(tail) <- assemble(remaining, reduced) do
        [row | tail]
      else
        _ -> nil
      end
    end)
  end
end
