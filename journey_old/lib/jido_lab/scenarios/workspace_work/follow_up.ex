defmodule Jido.Lab.LocalDecisionLog.FollowUp do
  def extract(transcript) do
    transcript
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reduce_while({:ok, []}, fn
      {"ACTION | " <> entry, number}, {:ok, actions} ->
        case parse_entry(entry) do
          {:ok, action} ->
            {:cont, {:ok, [action | actions]}}

          :error ->
            {:halt, {:error, Jido.Error.execution_error("Invalid action entry", line: number)}}
        end

      {_, _}, acc ->
        {:cont, acc}
    end)
    |> case do
      {:ok, actions} -> {:ok, %{actions: Enum.reverse(actions)}}
      {:error, _} = error -> error
    end
  end

  defp parse_entry(entry) do
    with [owner, due, task] when owner != "" and task != "" <-
           String.split(entry, " | ", parts: 3),
         {:ok, date} <- Date.from_iso8601(due) do
      {:ok, %{owner: owner, due: Date.to_iso8601(date), task: task}}
    else
      _ -> :error
    end
  end
end
