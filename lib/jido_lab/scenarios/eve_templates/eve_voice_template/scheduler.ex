defmodule Jido.Lab.EveTemplates.EveVoiceTemplate.Scheduler do
  @behaviour Jido.Plugin.Timer.DeliveryAdapter

  alias Jido.AgentServer

  def with_clock(now, run) do
    agent_id = Jido.Id.uuid7()
    owner = self()

    {:ok, clock} =
      Agent.start_link(
        fn -> %{now: now, owner: owner, attempts: [], pending: %{}, deliveries: []} end,
        name: name(agent_id)
      )

    try do
      run.(agent_id)
    after
      Agent.stop(clock)
    end
  end

  @impl true
  def reconcile(_context, definitions) when map_size(definitions) == 0, do: :ok
  def reconcile(_context, _definitions), do: {:error, :fixture_accepts_delayed_signals}

  @impl true
  def schedule(%{agent_id: agent_id}, delay_ms, signal) do
    Agent.update(name(agent_id), fn clock ->
      due_at = DateTime.add(clock.now, delay_ms, :millisecond)
      job = %{due_at: due_at, delay_ms: delay_ms, signal: signal}
      send(clock.owner, {__MODULE__, agent_id, :scheduled})

      %{
        clock
        | attempts: [job | clock.attempts],
          pending: Map.put_new(clock.pending, signal.id, job)
      }
    end)
  end

  def await_schedule(agent_id) do
    receive do
      {__MODULE__, ^agent_id, :scheduled} -> :ok
    after
      2_000 -> {:error, :missing_timer_schedule}
    end
  end

  def advance(agent_id, agent, now) do
    clock_name = name(agent_id)

    due =
      Agent.get_and_update(clock_name, fn clock ->
        ready = Enum.filter(Map.values(clock.pending), &(DateTime.compare(&1.due_at, now) != :gt))
        {ready, %{clock | now: now}}
      end)

    Enum.reduce_while(due, :ok, fn job, :ok ->
      case AgentServer.call(agent, job.signal) do
        {:ok, %{status: :committed}} ->
          Agent.update(clock_name, fn clock ->
            %{
              clock
              | pending: Map.delete(clock.pending, job.signal.id),
                deliveries: [job | clock.deliveries]
            }
          end)

          {:cont, :ok}

        other ->
          {:halt, {:error, {:reminder_delivery_failed, other}}}
      end
    end)
  end

  def snapshot(agent_id) do
    Agent.get(name(agent_id), &Map.take(&1, [:attempts, :pending, :deliveries]))
  end

  defp name(agent_id), do: {:global, {__MODULE__, agent_id}}
end
