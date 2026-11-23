defmodule Jido.Lab.MapRouting.Roads do
  @roads %{
    depot: [river: 2, hill: 4, clinic: 13],
    river: [depot: 2, clinic: 12, market: 3],
    market: [hill: 1, clinic: 2],
    hill: [clinic: 7],
    clinic: [market: 2],
    outpost: []
  }

  @costs for {from, roads} <- @roads, {to, cost} <- roads, into: %{}, do: {{from, to}, cost}

  def find(%{from: from, to: to, closed: closed}) do
    if Map.has_key?(@roads, from) and Map.has_key?(@roads, to) do
      pending = :gb_sets.singleton({0, from, [from]})
      search(pending, MapSet.new(), to, MapSet.new(closed))
    else
      %{status: :unknown_location}
    end
  end

  def grade(%{from: from, to: to, closed: closed, optimum: optimum}, path) do
    with [^from | _] <- path,
         ^to <- List.last(path),
         {:ok, segments} <- grade_segments(path, MapSet.new(closed)) do
      minutes = Enum.sum_by(segments, & &1.minutes)

      if minutes == optimum do
        {:ok, %{minutes: minutes, segments: segments}}
      else
        {:error, {:wrong_cost, minutes, optimum}}
      end
    else
      {:error, _} = error -> error
      _ -> {:error, :wrong_endpoints}
    end
  end

  defp search(pending, visited, finish, closed) do
    if :gb_sets.is_empty(pending) do
      %{status: :unreachable}
    else
      {{minutes, place, path}, remaining} = :gb_sets.take_smallest(pending)

      cond do
        place == finish ->
          %{status: :routed, path: Enum.reverse(path), minutes: minutes}

        MapSet.member?(visited, place) ->
          search(remaining, visited, finish, closed)

        true ->
          next =
            Enum.reduce(Map.fetch!(@roads, place), remaining, fn {neighbor, cost}, queue ->
              if MapSet.member?(closed, [place, neighbor]) do
                queue
              else
                :gb_sets.add({minutes + cost, neighbor, [neighbor | path]}, queue)
              end
            end)

          search(next, MapSet.put(visited, place), finish, closed)
      end
    end
  end

  defp grade_segments(path, closed) do
    path
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.reduce_while({:ok, []}, fn [from, to] = road, {:ok, segments} ->
      cond do
        MapSet.member?(closed, road) ->
          {:halt, {:error, {:closed_road, from, to}}}

        minutes = @costs[{from, to}] ->
          {:cont, {:ok, [%{from: from, to: to, minutes: minutes} | segments]}}

        true ->
          {:halt, {:error, {:unknown_road, from, to}}}
      end
    end)
    |> case do
      {:ok, segments} -> {:ok, Enum.reverse(segments)}
      {:error, _} = error -> error
    end
  end
end
