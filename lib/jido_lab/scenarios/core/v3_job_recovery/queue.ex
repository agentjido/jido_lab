defmodule Jido.Lab.V3JobRecovery.Queue do
  use Jido.Agent, name: "lab_job_recovery_queue"

  alias Jido.Lab.V3JobRecovery.Worker

  state do
    schema(
      Jido.Joi.object(%{
        pending: Jido.Joi.list(Jido.Joi.string()) |> Jido.Joi.default([]),
        attempts: Jido.Joi.map() |> Jido.Joi.default(%{}),
        alerts: Jido.Joi.map() |> Jido.Joi.default(%{}),
        receipts: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  routes do
    signal_source("/lab/job-recovery")

    route "lab.job_recovery.enqueue", as: :enqueue do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}),
        context: context do
        state = context.agent_state

        pending =
          if Map.has_key?(state.receipts, id),
            do: state.pending,
            else: Enum.uniq(state.pending ++ [id])

        {:ok, %{state: %{state | pending: pending}, reply: %{pending: pending}}}
      end

      state(from: output(:state))
      reply("lab.job_recovery.queued", from: output(:reply))
    end

    route "lab.job_recovery.attempt", as: :attempt do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}),
        context: context do
        process_job(id, context.agent_state)
      end

      state(from: output(:state))
      reply("lab.job_recovery.attempted", from: output(:reply))
    end
  end

  defp process_job(id, state) do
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
