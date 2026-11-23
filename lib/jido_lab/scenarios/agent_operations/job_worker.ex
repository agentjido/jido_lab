defmodule Jido.Lab.V3JobRecovery.Worker do
  def start_link(failures) do
    Agent.start_link(fn -> %{failures: failures, calls: []} end, name: __MODULE__)
  end

  def perform(id, attempt) do
    Agent.get_and_update(__MODULE__, fn state ->
      outcome =
        if attempt <= state.failures,
          do: {:error, :temporarily_unavailable},
          else: {:ok, "report complete"}

      {outcome, %{state | calls: [%{job_id: id, attempt: attempt} | state.calls]}}
    end)
  end

  def calls, do: Agent.get(__MODULE__, &Enum.reverse(&1.calls))
end
