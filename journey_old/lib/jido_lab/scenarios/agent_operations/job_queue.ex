defmodule Jido.Lab.Journeys.AgentOperations.JobQueue do
  alias Jido.Lab.V3JobRecovery.Worker

  def process_job(id, state) do
    cond do
      Map.has_key?(state.receipts, id) ->
        result(state, :replayed, id)

      id in state.pending ->
        attempt = Map.get(state.attempts, id, 0) + 1
        state = put_in(state.attempts[id], attempt)
        finish_attempt(Worker.perform(id, attempt), state, id, attempt)

      true ->
        {:error, :job_not_queued}
    end
  end

  defp finish_attempt({:error, :temporarily_unavailable}, state, id, attempt) do
    alert = %{reason: "temporarily unavailable", first_attempt: attempt}
    state = %{state | alerts: Map.put_new(state.alerts, id, alert)}
    result(state, :retry_pending, id)
  end

  defp finish_attempt({:ok, value}, state, id, attempt) do
    receipt = %{job_id: id, attempt: attempt, result: value}
    state = %{state | pending: List.delete(state.pending, id)}
    result(put_in(state.receipts[id], receipt), :completed, id)
  end

  defp result(state, status, id), do: {:ok, %{state: state, reply: %{status: status, id: id}}}
end
