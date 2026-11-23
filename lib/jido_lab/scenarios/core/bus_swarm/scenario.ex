defmodule Jido.Lab.BusSwarm do
  use Jido.Lab.Scenario

  alias Jido.AgentServer
  alias Jido.Lab.{BusSwarm.Agent, Runtime}
  alias Jido.Plugin.Bus.Client
  alias Jido.Signal.Bus

  @impl true
  def definition do
    %{
      id: "lab-bus-swarm",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_signal),
      summary:
        "Publish one work signal and check delivery to the selected number of subscribers.",
      fields: [
        %{id: "count", label: "Subscribers", default: "2", choices: ["1", "2", "3"]}
      ]
    }
  end

  @impl true
  def setup(%{"count" => count}), do: {:ok, %{count: String.to_integer(count)}}

  @impl true
  def steps,
    do: [{"Publish one work signal", &publish/1}, {"Compare subscriber receipts", &verify/1}]

  defp publish(state) do
    name = "jido-lab-swarm-#{System.unique_integer([:positive])}"
    signal = Agent.work_signal!(%{task: "Check inventory"})

    with {:ok, bus} <- Bus.start_link(name: name, jido: Runtime) do
      try do
        with_workers(state.count, name, [], fn workers ->
          with {:ok, [_record]} <- Bus.publish(bus, [signal]),
               :ok <- await_receipts(workers, signal.data.task, deadline()) do
            receipts = Enum.map(workers, &elem(&1, 0))

            {:ok, Map.put(state, :receipts, receipts),
             [{"Input signal", signal.type}, {"Signal ID", signal.id}, {"Task", signal.data.task}]}
          end
        end)
      after
        GenServer.stop(bus)
      end
    end
  end

  defp with_workers(0, _bus, workers, run), do: run.(workers)

  defp with_workers(index, bus, workers, run) do
    Runtime.with_agent(
      Agent,
      fn agent -> with_workers(index - 1, bus, [{index, agent} | workers], run) end,
      plugin_runtime_options: [{Client, bus: bus, jido: Runtime}]
    )
  end

  defp await_receipts([], _task, _deadline), do: :ok

  defp await_receipts([{index, agent} | workers] = pending, task, deadline) do
    case AgentServer.snapshot(agent) do
      %{agent: %{state: %{task: ^task}}} ->
        await_receipts(workers, task, deadline)

      %AgentServer.Snapshot{} ->
        if System.monotonic_time(:millisecond) < deadline do
          Process.sleep(10)
          await_receipts(pending, task, deadline)
        else
          {:error, {:missing_receipt, index}}
        end

      {:error, _reason} = error ->
        error
    end
  end

  defp deadline, do: System.monotonic_time(:millisecond) + 1_500

  defp verify(state) do
    if state.receipts == Enum.to_list(1..state.count) do
      {:ok, state,
       [{"Subscriber receipts", Enum.map_join(state.receipts, ", ", &"Subscriber #{&1}")}]}
    else
      {:error, {:receipt_mismatch, state.receipts}}
    end
  end
end
