defmodule JidoLab.Scenarios.ReadOnly do
  use JidoLab.Scenario, sources: ["../workspace.ex"]

  alias Jido.Workspace
  alias JidoLab.Workspace, as: LabWorkspace

  @impl true
  def definition do
    %{
      id: "read-only",
      packages: ~w(jido_workspace jido_shell),
      chapter: "Workspace",
      group: "Access policy",
      title: "Refuse a command in a read-only workspace",
      description:
        "Try a command through the public Workspace API and check that no file appears.",
      guide: """
      This scenario expects a policy denial. The run passes only if Workspace
      denies the selected command and the file tree stays empty.
      """,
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
    with {:ok, workspace} <- Workspace.open(policy: :read_only) do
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
    case Workspace.list(state.workspace) do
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

    case LabWorkspace.execute(state.workspace, command) do
      {:error, %Workspace.Error{code: :policy_denied}} ->
        {:ok, state, [{"Command", command}, {"Result", "Policy denied execution."}]}

      result ->
        {:error, {:expected_policy_denial, result}}
    end
  end
end
