defmodule JidoLab.Experiments.RepositoryInvestigation.Scenario do
  @behaviour JidoLab.Experiments.Scenario
  alias Jido.Topology.Controller
  alias JidoLab.Experiments.RepositoryInvestigation.{Corpus, Topology, Coordinator, Presentation}
  import JidoLab.Experiments.Snapshot, only: [snapshot: 3]
  def question, do: "How does Jido wait for topology readiness and bind parent-child agents?"

  def definition,
    do: %{
      id: "repository-investigation",
      number: "04",
      title: "Repository investigation",
      runner: __MODULE__.Runner,
      controllers: __MODULE__.Controllers,
      topic: "repository-investigation:run",
      presentation: Presentation,
      rounds: 14,
      min_agents: 4,
      max_agents: 4,
      default_agents: 4,
      preserve_observation: true
    }

  def topology(4), do: topology(4, Corpus.root())

  def topology(4, root),
    do:
      Topology.new!(
        id: "repository-investigation",
        input: %{
          source_state: %{corpus: Corpus.capture(root)},
          coordinator_state: %{question: question()}
        }
      )

  def interval, do: 700

  def emit(controller, view) do
    {:ok, signal} =
      Coordinator.advance_signal(%{
        round: view.round + 1,
        analyst: Controller.whereis_agent(controller, :analyst),
        retriever: Controller.whereis_agent(controller, :retriever),
        reviewer: Controller.whereis_agent(controller, :reviewer)
      })

    :ok =
      Jido.AgentServer.cast(
        Controller.whereis_agent(controller, :coordinator),
        signal
      )

    "#{view.run_id}:#{view.round + 1}"
  end

  def read_agents(controller, 4) do
    [:coordinator, :analyst, :retriever, :reviewer]
    |> Enum.with_index(1)
    |> Enum.map(fn {role, id} ->
      agent = snapshot(Controller.whereis_agent(controller, role), id, to_string(role))
      %{agent | state: Map.drop(agent.state, [:corpus])}
    end)
  end

  def observe([coordinator | _]), do: coordinator.state

  def reset_observation,
    do: %{
      received: 0,
      phase: "inventory",
      question: question(),
      inventory: %{},
      report: nil,
      review: %{},
      events: [],
      paths: [],
      error: nil
    }

  def delivered?(view), do: view.observation.received == view.round
  def finished?(view), do: view.observation.phase == "complete"
  def failure(view), do: view.observation.error
end
