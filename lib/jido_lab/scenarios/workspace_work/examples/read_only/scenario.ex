defmodule Jido.Lab.ReadOnly do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../../../workspace.ex"]

  alias Jido.Lab.Journeys.WorkspaceWork.Agent

  alias Jido.Realm.Host, as: Realm
  alias Jido.Lab.Workspace, as: LabWorkspace
  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "read-only",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.workspace.command")},
      packages: ~w(jido jido_realm jido_shell),
      summary: "Ask an agent to run a command in a read-only workspace and check for changes.",
      fields: [
        %{
          id: "command",
          label: "Command to attempt",
          default: "touch",
          choices: ["touch", "write"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"command" => command}) do
    with {:ok, workspace} <- Realm.open(policy: :read_only) do
      {:ok, %{workspace: workspace, command: command}}
    end
  end

  @impl true
  def commands, do: [{"list", "List files through Workspace", &inspect_files/1}]

  @impl true
  defdelegate close(state), to: LabWorkspace

  @impl true
  def steps do
    [
      {"Inspect the starting tree", &inspect_files/1},
      {"Try the command", &attempt/1},
      {"Verify the tree is empty", &inspect_files/1}
    ]
  end

  defp inspect_files(state) do
    case Realm.list(state.workspace) do
      {:ok, []} -> {:ok, state, [{"Files", "Empty"}]}
      {:ok, entries} -> {:error, {:unexpected_files, entries}}
      {:error, _} = error -> error
    end
  end

  defp attempt(state) do
    command =
      case state.command do
        "touch" -> "touch /blocked.txt"
        "write" -> "write /blocked.txt content"
      end

    signal = Agent.command_signal!(%{command: command})

    with {:ok, %{decision: :denied}} <-
           Agent.with_fixture(fn agent ->
             Runtime.call(agent, signal, context: %{workspace: state.workspace})
           end) do
      {:ok, state,
       [
         {"Input signal", signal.type},
         {"Command", command},
         {"Result", "Policy denied execution."}
       ]}
    end
  end
end
