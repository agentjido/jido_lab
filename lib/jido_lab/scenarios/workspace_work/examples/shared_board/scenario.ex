defmodule Jido.Lab.SharedBoard do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../../../workspace.ex"]

  alias Jido.Lab.Journeys.WorkspaceWork.Agent

  alias Jido.Realm.Host, as: Realm
  alias Jido.Lab.Workspace, as: LabWorkspace
  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "workspace-shared-board",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.board.post")},
      packages: ~w(jido jido_realm jido_vfs),
      summary: "Pass an observation between two agents through files in one local workspace.",
      fields: [%{id: "observation", label: "Observation", default: "Two listings need photos"}]
    }
  end

  @impl true
  def setup(%{"observation" => observation}) do
    with {:ok, workspace} <- Realm.open(policy: :full_access) do
      {:ok, %{workspace: workspace, observation: observation}}
    end
  end

  @impl true
  def steps do
    [
      {"Post an observation", &post/1},
      {"Read it from a second worker", &respond/1},
      {"Check the shared files", &verify/1}
    ]
  end

  @impl true
  def commands, do: [{"list", "ls /", &LabWorkspace.run_command(&1, "ls /")}]

  @impl true
  defdelegate close(state), to: LabWorkspace

  defp post(state) do
    signal = Agent.post_signal!(%{observation: state.observation})

    with {:ok, %{observation: observation}} <- call(state, signal) do
      {:ok, state, [{"Input signal", signal.type}, {"Observer posted", observation}]}
    end
  end

  defp respond(state) do
    signal = Agent.review_signal!(%{})

    with {:ok, %{observation: observation}} <- call(state, signal) do
      {:ok, state, [{"Input signal", signal.type}, {"Reviewer read", observation}]}
    end
  end

  defp call(state, signal) do
    Agent.with_fixture(fn agent ->
      Runtime.call(agent, signal, context: %{workspace: state.workspace})
    end)
  end

  defp verify(state) do
    observation = state.observation
    receipt = "Reviewed: " <> observation

    with {:ok, ^observation} <- Realm.read(state.workspace, "/observer.txt"),
         {:ok, ^receipt} <- Realm.read(state.workspace, "/reviewer.txt") do
      {:ok, state, [{"observer.txt", observation}, {"reviewer.txt", receipt}]}
    else
      result -> {:error, {:unexpected_board, result}}
    end
  end
end
