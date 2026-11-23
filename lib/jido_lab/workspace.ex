defmodule Jido.Lab.Workspace do
  @moduledoc "Shared fixture, command, and inspection helpers for Workspace scenarios."

  alias Jido.Realm.Host, as: Realm

  def setup(%{"input" => input}) do
    with {:ok, workspace} <- Realm.open(policy: :full_access) do
      case Realm.write(workspace, "/input.txt", input) do
        :ok ->
          {:ok, %{workspace: workspace, input: input}}

        {:error, _} = error ->
          Realm.close(workspace)
          error
      end
    end
  end

  def close(state), do: Realm.close(state.workspace)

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
    Realm.run(workspace, command, timeout_ms: 2_000, output_limit: 4_096)
  end
end
