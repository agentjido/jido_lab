defmodule JidoLab.Scenarios.CalculatorRepair do
  use JidoLab.Scenario,
    sources: [
      "../work/repair_agent.ex",
      "../work/calculator_tools.ex",
      "../../../priv/jido_work/skills/jido/SKILL.md",
      "../../../priv/jido_work/skills/jido/references/commands.md"
    ]

  alias Jido.Workspace
  alias JidoLab.Evidence
  alias JidoLab.Work.{CalculatorTools, RepairAgent}
  alias JidoLab.Workspace, as: LabWorkspace

  @impl true
  def definition do
    %{
      id: "calculator-repair",
      packages: ~w(jido jido_ai jido_workspace jido_shell jido_vfs),
      chapter: "Workspace",
      fixture: "In-memory workspace and scripted model",
      group: "Jido Work",
      title: "Repair a calculator and verify it through Jido Shell",
      description:
        "Run a scripted ReAct agent that loads a skill and repairs a file in Jido VFS.",
      guide: """
      Select the fault in `add/2`. A scripted model asks the Jido ReAct agent to load the
      `jido` skill and its command reference. The agent reads the source, replaces one
      faulty expression, and reads the result with `cat` through Jido Shell. The last
      step uses Jido Shell again and checks the entire file against the expected source.
      Each run has its own in-memory workspace.
      """,
      fields: [
        %{
          id: "fault",
          label: "Calculator fault",
          default: "subtraction",
          choices: ["subtraction", "multiplication"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"fault" => fault}) do
    id = Jido.Id.uuid7()
    source = CalculatorTools.broken_source(fault)

    with {:ok, workspace} <- Workspace.open(id: id, adapter_opts: [name: id]) do
      with :ok <- Workspace.write(workspace, CalculatorTools.path(), source),
           {:ok, shell} <- Workspace.shell(workspace) do
        {:ok, %{workspace: workspace, id: id, shell: shell, original: source}}
      else
        {:error, _reason} = error ->
          Workspace.close(workspace)
          error
      end
    end
  end

  @impl true
  def steps do
    [
      {"Inspect the faulty calculator", &inspect_calculator/1},
      {"Run the Jido Work agent", &repair/1},
      {"Verify the repaired file through Jido Shell", &verify/1}
    ]
  end

  @impl true
  def commands, do: [{"cat", CalculatorTools.command(), &show_source/1}]

  @impl true
  defdelegate close(state), to: LabWorkspace

  defp inspect_calculator(%{original: original} = state) do
    case Workspace.read(state.workspace, CalculatorTools.path()) do
      {:ok, ^original} -> {:ok, state, [{"Original source", original}]}
      {:ok, actual} -> {:error, {:unexpected_starting_source, actual}}
      {:error, _reason} = error -> error
    end
  end

  defp repair(state) do
    with {:ok, reply, tools} <- RepairAgent.repair(state.id, state.shell) do
      {:ok, state, [{"Successful tool calls", Enum.join(tools, " → ")}, {"Agent reply", reply}]}
    end
  end

  defp verify(state) do
    with {:ok, output} <- CalculatorTools.read_with_shell(state.shell) do
      if output == CalculatorTools.repaired_source() do
        {:ok, state,
         %Evidence{
           summary: "Shell output matches the repaired source.",
           values: shell_evidence(output),
           source: %{file: "calculator_tools.ex", focus: "def read_with_shell"}
         }}
      else
        {:error, {:unexpected_shell_output, output}}
      end
    end
  end

  defp show_source(state) do
    with {:ok, output} <- CalculatorTools.read_with_shell(state.shell) do
      {:ok, state, shell_evidence(output)}
    end
  end

  defp shell_evidence(output),
    do: [{"Jido Shell command", CalculatorTools.command()}, {"Output", output}]
end
