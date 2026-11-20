defmodule JidoLab.Scenarios.AgentCopy do
  use JidoLab.Scenario, sources: ["../workspace.ex", "../agent_runtime.ex"]

  alias Jido.Workspace
  alias JidoLab.Workspace, as: LabWorkspace

  defmodule ReportAgent do
    use Jido.Agent, name: "lab_report_agent"

    routes do
      signal_source("/jido-lab/report")

      route "lab.report.copy", as: :copy do
        action %{}, context: context do
          case JidoLab.Workspace.execute(
                 context.workspace,
                 "cp /input.txt /report.txt"
               ) do
            {:ok, %{exit_status: 0}} -> {:ok, %{}}
            {:ok, result} -> {:error, {:command_failed, result.exit_status}}
            {:error, _} = error -> error
          end
        end
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "agent-copy",
      packages: ~w(jido jido_workspace),
      chapter: "Workspace",
      group: "Agent actions",
      title: "Copy a workspace file with a Jido agent",
      description: "Send a signal to a Jido agent. Its action runs a virtual copy command.",
      guide: """
      The first step reads `/input.txt` from a temporary Workspace. The next step
      sends a signal to a Jido agent. Its action runs `cp` through Workspace.
      The last step reads `/report.txt` directly and compares it with your input.
      """,
      fields: [%{id: "input", label: "Report contents", default: "The lab report is ready."}]
    }
  end

  @impl true
  defdelegate setup(config), to: LabWorkspace

  @impl true
  defdelegate commands(), to: LabWorkspace

  @impl true
  defdelegate close(state), to: LabWorkspace

  @impl true
  def steps do
    [
      {"Inspect the input file", &LabWorkspace.run_command(&1, "cat /input.txt")},
      {"Send the copy signal", &send_copy/1},
      {"Verify the report", &verify_report/1}
    ]
  end

  defp send_copy(state) do
    JidoLab.AgentRuntime.with_agent(ReportAgent, fn agent ->
      signal = Jido.Signal.new!("lab.report.copy", %{}, source: "/jido-lab/report")

      case Jido.AgentServer.call(agent, signal, context: %{workspace: state.workspace}) do
        {:ok, %{status: :committed}} ->
          {:ok, state, [{"Signal", signal.type}, {"Command", "cp /input.txt /report.txt"}]}

        result ->
          {:error, {:copy_turn_failed, result}}
      end
    end)
  end

  defp verify_report(state) do
    with {:ok, actual} <- Workspace.read(state.workspace, "/report.txt") do
      if actual == state.input do
        {:ok, state, [{"Check", "Report bytes match the configured input."}, {"Report", actual}]}
      else
        {:error, {:unexpected_report, actual}}
      end
    end
  end
end
