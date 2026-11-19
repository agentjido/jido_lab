defmodule JidoLab.Experiments.SourceIndex.Scenario do
  @behaviour JidoLab.Experiments.Scenario
  alias Jido.Topology.Controller
  alias JidoLab.Experiments.SourceIndex.{Source, Topology, Coordinator, Presentation}
  import JidoLab.Experiments.Snapshot, only: [snapshot: 3]

  def definition,
    do: %{
      id: "source-index",
      number: "05",
      title: "One actor per source file",
      runner: __MODULE__.Runner,
      controllers: __MODULE__.Controllers,
      topic: "source-index:run",
      presentation: Presentation,
      rounds: 1,
      min_agents: 1,
      max_agents: 32,
      default_agents: 8,
      count_label: "Concurrent parsers",
      count_unit: "concurrent parsers",
      preserve_observation: true
    }

  def topology(concurrency), do: topology(concurrency, Source.root())

  def topology(concurrency, root) do
    files = Source.capture(root)
    coordinator = %{files: Enum.map(files, &Map.drop(&1, [:source])), concurrency: concurrency}
    Topology.new!(id: "source-index", input: %{files: files, coordinator: coordinator})
  end

  def step_limit([coordinator | _]),
    do: ceil(length(coordinator.state.files) / coordinator.state.concurrency)

  def interval, do: 700

  def emit(controller, view) do
    {:ok, signal} = Coordinator.batch_signal(%{round: view.round + 1})

    :ok =
      Jido.AgentServer.cast(
        Controller.whereis_agent(controller, :coordinator),
        signal
      )

    "#{view.run_id}:#{view.round + 1}"
  end

  def read_agents(controller, _count) do
    coordinator = snapshot(Controller.whereis_agent(controller, :coordinator), 1, "coordinator")

    [
      coordinator
      | Enum.map(coordinator.state.files, fn file ->
          actor =
            snapshot(Controller.whereis_agent(controller, :files, file.path), file.id, "file")

          %{actor | state: %{actor.state | file: Map.drop(actor.state.file, [:source])}}
        end)
    ]
  end

  def observe([coordinator | _]), do: coordinator.state

  def reset_observation,
    do: %{
      files: [],
      concurrency: 8,
      received: 0,
      results: %{},
      pending: [],
      events: [],
      error: nil
    }

  def delivered?(view),
    do: view.observation.received == view.round and view.observation.pending == []

  def finished?(view), do: map_size(view.observation.results) == length(view.observation.files)
  def failure(view), do: view.observation.error
end
