defmodule Jido.Lab.CalculatorRepair do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../calculator_tools.ex",
      "../../../../../../priv/jido_work/skills/jido/SKILL.md",
      "../../../../../../priv/jido_work/skills/jido/references/commands.md"
    ]

  alias Jido.Lab.Journeys.SoftwareDelivery.Agent

  alias Jido.Realm.Host, as: Realm
  alias Jido.Lab.Evidence
  alias Jido.Lab.CalculatorRepair.CalculatorTools
  alias Jido.Lab.Workspace, as: LabWorkspace

  @impl true
  def definition do
    %{
      id: "calculator-repair",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "ai do"},
      packages: ~w(jido jido_ai jido_realm jido_shell jido_vfs),
      fixture: "In-memory workspace and scripted model",
      summary: "Run a scripted ReAct agent that loads a skill and repairs a file in Jido VFS.",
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

    with {:ok, workspace} <- Realm.open(id: id, adapter_opts: [name: id]) do
      with :ok <- Realm.write(workspace, CalculatorTools.path(), source),
           {:ok, shell} <- Realm.shell(workspace) do
        {:ok, %{workspace: workspace, id: id, shell: shell, original: source}}
      else
        {:error, _reason} = error ->
          Realm.close(workspace)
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
    case Realm.read(state.workspace, CalculatorTools.path()) do
      {:ok, ^original} -> {:ok, state, [{"Original source", original}]}
      {:ok, actual} -> {:error, {:unexpected_starting_source, actual}}
      {:error, _reason} = error -> error
    end
  end

  defp repair(state) do
    with {:ok, reply, tools, signal_type} <- Agent.repair_calculator(state.id, state.shell) do
      {:ok, state,
       %Evidence{
         values: [
           {"Input signal", signal_type},
           {"Successful tool calls", Enum.join(tools, " → ")},
           {"Agent reply", reply}
         ],
         source: %{file: "agent.ex", focus: "signal = request_signal!"}
       }}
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
