defmodule Jido.Lab.AgentCopy do
  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../../../workspace.ex", "../../../../runtime.ex"]

  alias Jido.Lab.Journeys.WorkspaceWork.Agent

  alias Jido.Realm.Host, as: Realm
  alias Jido.Lab.Workspace, as: LabWorkspace

  @impl true
  def definition do
    %{
      id: "agent-copy",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.report.copy")},
      packages: ~w(jido jido_realm),
      summary: "Send a signal to a Jido agent. Its action runs a virtual copy command.",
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
    Agent.with_fixture(fn agent ->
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
    with {:ok, actual} <- Realm.read(state.workspace, "/report.txt") do
      if actual == state.input do
        {:ok, state, [{"Check", "Report bytes match the configured input."}, {"Report", actual}]}
      else
        {:error, {:unexpected_report, actual}}
      end
    end
  end
end
