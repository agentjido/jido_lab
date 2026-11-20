defmodule JidoLab.Scenarios.SharedBoard do
  use JidoLab.Scenario, sources: ["../workspace.ex"]

  alias Jido.Workspace
  alias JidoLab.Workspace, as: LabWorkspace

  @impl true
  def definition do
    %{
      id: "workspace-shared-board",
      packages: ~w(jido_workspace jido_vfs),
      chapter: "Workspace",
      group: "Local artifacts",
      title: "Coordinate workers through shared files",
      description: "Pass an observation between two tasks through files in one local workspace.",
      fields: [%{id: "observation", label: "Observation", default: "Two listings need photos"}]
    }
  end

  @impl true
  def setup(%{"observation" => observation}) do
    with {:ok, workspace} <- Workspace.open(policy: :full_access) do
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
    task =
      Task.async(fn -> Workspace.write(state.workspace, "/observer.txt", state.observation) end)

    with :ok <- Task.await(task) do
      {:ok, state, [{"Observer posted", state.observation}]}
    end
  end

  defp respond(state) do
    task =
      Task.async(fn ->
        with {:ok, observation} <- Workspace.read(state.workspace, "/observer.txt"),
             :ok <- Workspace.write(state.workspace, "/reviewer.txt", confirm(observation)) do
          {:ok, observation}
        end
      end)

    with {:ok, observation} <- Task.await(task) do
      {:ok, state, [{"Reviewer read", observation}]}
    end
  end

  defp verify(state) do
    observation = state.observation
    receipt = confirm(observation)

    with {:ok, ^observation} <- Workspace.read(state.workspace, "/observer.txt"),
         {:ok, ^receipt} <- Workspace.read(state.workspace, "/reviewer.txt") do
      {:ok, state, [{"observer.txt", observation}, {"reviewer.txt", receipt}]}
    else
      result -> {:error, {:unexpected_board, result}}
    end
  end

  defp confirm(observation), do: "Reviewed: " <> observation
end
