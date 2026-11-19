defmodule JidoLab.Workspace do
  @moduledoc "Shared fixture, command, and inspection helpers for Workspace scenarios."

  alias Jido.Workspace

  def setup(%{"input" => input}) do
    with {:ok, workspace} <- Workspace.open(policy: :full_access) do
      case Workspace.write(workspace, "/input.txt", input) do
        :ok ->
          {:ok, %{workspace: workspace, input: input}}

        {:error, _} = error ->
          Workspace.close(workspace)
          error
      end
    end
  end

  def close(state), do: Workspace.close(state.workspace)

  def commands do
    [
      {"pwd", "pwd", &run_command(&1, "pwd")},
      {"ls", "ls /", &run_command(&1, "ls /")},
      {"cat", "cat /input.txt", &run_command(&1, "cat /input.txt")}
    ]
  end

  def run_command(state, command) do
    with {:ok, result} <- execute(state.workspace, command) do
      {:ok, state, [{"Exit status", inspect(result.exit_status)}, {"Output", result.output}]}
    end
  end

  def execute(workspace, command) do
    Workspace.run(workspace, command, timeout_ms: 2_000, output_limit: 4_096)
  end
end
