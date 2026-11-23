defmodule JidoLab.Experiments.RoundTrip.Scenario do
  @moduledoc false
  @behaviour JidoLab.Experiments.Scenario
  alias Jido.Topology.Controller
  alias JidoLab.Experiments.Snapshot

  def definition,
    do: %{
      id: "round-trip",
      number: "02",
      title: "Request and reply",
      runner: JidoLab.Experiments.RoundTrip.Runner,
      controllers: JidoLab.Experiments.RoundTrip.Controllers,
      topic: "round-trip:run",
      presentation: JidoLab.Experiments.RoundTrip.Presentation,
      rounds: 12,
      min_agents: 2,
      max_agents: 100,
      default_agents: 12
    }

  def observe(agents),
    do: %{total: Enum.sum(Enum.map(agents, & &1.received)), reply_ids: replies(agents)}

  def reset_observation, do: %{total: 0, reply_ids: []}

  def topology(count),
    do:
      JidoLab.Experiments.RoundTrip.Topology.new!(
        id: "round-trip",
        input: %{worker_count: count - 1}
      )

  def interval, do: 2_700

  def emit(controller, view) do
    request_id = "#{view.run_id}:#{view.round + 1}"
    bus = Controller.whereis_bus(controller, :work)
    leader = Controller.whereis_agent(controller, :leader)

    {:ok, signal} =
      JidoLab.Experiments.RoundTrip.Agent.begin_exchange_signal(%{
        bus: bus,
        request_id: request_id
      })

    {:ok, _} = Jido.AgentServer.call(leader, signal)
    request_id
  end

  def read_agents(controller, count) do
    [
      Snapshot.snapshot(Controller.whereis_agent(controller, :leader), 1, "leader")
      | for(
          i <- 1..(count - 1),
          do:
            Snapshot.snapshot(Controller.whereis_agent(controller, :workers, i), i + 1, "worker")
        )
    ]
  end

  def replies([leader | workers]) do
    for worker <- workers, worker.agent_id in leader.state.responders, do: worker.id
  end

  def replies([]), do: []

  def delivered?(view) do
    [leader | workers] = view.agents

    leader.state.sent == view.round and
      leader.received == view.round * (view.count - 1) and
      length(leader.state.responders) == view.count - 1 and
      Enum.all?(workers, &(&1.received == view.round))
  end
end
