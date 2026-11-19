defmodule JidoLab.Experiments.Stigmergy.Scenario do
  @behaviour JidoLab.Experiments.Scenario
  alias Jido.Topology.Controller
  alias JidoLab.Experiments.Stigmergy.{World, Worker, Environment, Topology, Presentation}
  import JidoLab.Experiments.Snapshot, only: [snapshot: 3]

  def definition,
    do: %{
      id: "stigmergy",
      number: "03",
      title: "Shared trails",
      runner: __MODULE__.Runner,
      controllers: __MODULE__.Controllers,
      topic: "stigmergy:run",
      presentation: Presentation,
      rounds: 100,
      preserve_observation: true,
      min_agents: 2,
      max_agents: 100,
      default_agents: 12
    }

  def topology(count), do: topology(count, :rand.uniform(1_000_000_000))

  def topology(count, seed),
    do:
      Topology.new!(
        id: "stigmergy",
        input: %{workers: count - 1, environment_state: %{world: World.initial(seed)}}
      )

  def interval, do: 450

  def emit(controller, view) do
    tick = view.round + 1
    environment = Controller.whereis_agent(controller, :environment)
    world = Jido.AgentServer.agent(environment).state.world |> World.prepare(tick)

    workers =
      for i <- 1..(view.count - 1) do
        pid = Controller.whereis_agent(controller, :workers, i)
        {:ok, signal} = Worker.move_signal(%{world: world, id: i + 1, tick: tick})
        {:ok, _} = Jido.AgentServer.call(pid, signal)
        Jido.AgentServer.agent(pid).state.walker
      end

    {:ok, signal} = Environment.commit_signal(%{workers: workers, tick: tick})
    {:ok, _} = Jido.AgentServer.call(environment, signal)
    "#{view.run_id}:#{tick}"
  end

  def read_agents(controller, count) do
    [
      snapshot(Controller.whereis_agent(controller, :environment), 1, "environment")
      | for(
          i <- 1..(count - 1),
          do: snapshot(Controller.whereis_agent(controller, :workers, i), i + 1, "worker")
        )
    ]
  end

  def observe([environment | _]), do: environment.state.world
  def reset_observation, do: World.initial()
  def delivered?(view), do: Enum.all?(view.agents, &(&1.received == view.round))
end
