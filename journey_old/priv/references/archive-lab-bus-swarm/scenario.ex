defmodule JidoLab.Experiments.BusSwarm.Scenario do
  @moduledoc false
  @behaviour JidoLab.Experiments.Scenario
  import JidoLab.Experiments.Snapshot, only: [snapshot: 3]
  alias Jido.Topology.Controller

  def definition,
    do: %{
      id: "bus-swarm",
      number: "01",
      title: "Bus swarm",
      runner: JidoLab.Experiments.Runner,
      controllers: JidoLab.Experiments.BusSwarm.Controllers,
      topic: "swarm:run",
      presentation: JidoLab.Experiments.BusSwarm.Presentation,
      rounds: 12,
      min_agents: 2,
      max_agents: 100,
      default_agents: 12
    }

  def topology(count),
    do: JidoLab.Experiments.BusSwarm.Topology.new!(id: "lab-run", input: %{agent_count: count})

  def interval, do: 1_000

  def emit(controller, _view) do
    {:ok, signal} = JidoLab.Experiments.BusSwarm.Worker.work_signal(%{})
    {:ok, [_]} = Jido.Signal.Bus.publish(Controller.whereis_bus(controller, :work), [signal])
    signal.id
  end

  def read_agents(controller, count) do
    for i <- 1..count do
      snapshot(Controller.whereis_agent(controller, :workers, i), i, "worker")
    end
  end

  def delivered?(view), do: Enum.all?(view.agents, &(&1.received == view.round))
  def observe(agents), do: %{total: Enum.sum(Enum.map(agents, & &1.received))}
  def reset_observation, do: %{total: 0}
end
