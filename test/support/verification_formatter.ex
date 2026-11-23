defmodule Jido.Lab.VerificationFormatter do
  @moduledoc false
  use GenServer

  @impl true
  def init(_opts), do: {:ok, []}

  @impl true
  def handle_cast({:test_finished, %ExUnit.Test{name: name, state: state}}, checks) do
    if status = status(state) do
      name = name |> Atom.to_string() |> String.replace_prefix("test ", "")
      {:noreply, [%{name: name, status: status} | checks]}
    else
      {:noreply, checks}
    end
  end

  def handle_cast({:suite_finished, _times}, checks) do
    IO.puts("\nJIDO_LAB_TEST_SUMMARY " <> Jason.encode!(Enum.sort_by(checks, & &1.name)))
    {:noreply, checks}
  end

  def handle_cast(_event, checks), do: {:noreply, checks}

  defp status(nil), do: "Passed"
  defp status({:failed, _}), do: "Failed"
  defp status({:invalid, _}), do: "Failed"
  defp status({:skipped, _}), do: "Skipped"
  defp status(_), do: nil
end
