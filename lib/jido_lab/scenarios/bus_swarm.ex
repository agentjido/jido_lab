defmodule JidoLab.Scenarios.BusSwarm do
  use JidoLab.Scenario

  alias Jido.Signal
  alias Jido.Signal.Bus

  @impl true
  def definition do
    %{
      id: "lab-bus-swarm",
      packages: ~w(jido_signal),
      chapter: "Core",
      group: "Signal delivery",
      title: "Fan out work on a local signal bus",
      description:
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

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp publish(state) do
    name = "jido-lab-swarm-#{System.unique_integer([:positive])}"
    signal = Signal.new!("lab.swarm.work", %{task: "Check inventory"}, source: "/jido-lab/swarm")

    with {:ok, bus} <- Bus.start_link(name: name) do
      try do
        workers =
          for index <- 1..state.count do
            {index, Task.async(fn -> await_signal(signal, index) end)}
          end

        try do
          with :ok <- subscribe(bus, signal.type, workers),
               {:ok, [_record]} <- Bus.publish(bus, [signal]) do
            receipts = Task.await_many(Enum.map(workers, &elem(&1, 1)), 2_000)

            {:ok, Map.put(state, :receipts, receipts),
             [{"Signal ID", signal.id}, {"Task", signal.data.task}]}
          end
        after
          Enum.each(workers, fn {_index, task} -> Task.shutdown(task, :brutal_kill) end)
        end
      after
        GenServer.stop(bus)
      end
    end
  end

  defp subscribe(bus, type, workers) do
    Enum.reduce_while(workers, :ok, fn {index, task}, :ok ->
      case Bus.subscribe(bus, type, target: task.pid, subscription_id: "worker-#{index}") do
        {:ok, _subscription} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp await_signal(signal, index) do
    receive do
      {:signal, ^signal} -> index
    after
      1_500 -> {:missing_receipt, index}
    end
  end

  defp verify(state) do
    if state.receipts == Enum.to_list(1..state.count) do
      {:ok, state,
       [{"Subscriber receipts", Enum.map_join(state.receipts, ", ", &"Subscriber #{&1}")}]}
    else
      {:error, {:receipt_mismatch, state.receipts}}
    end
  end
end
