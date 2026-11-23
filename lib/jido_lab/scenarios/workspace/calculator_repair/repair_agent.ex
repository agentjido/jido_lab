defmodule Jido.Lab.CalculatorRepair.RepairAgent do
  @moduledoc "Runs the calculator repair with a real ReAct agent and a scripted model."

  use Jido.AI.Agent, name: "lab_calculator_repair"

  alias Jido.Lab.CalculatorRepair.{CalculatorTools, OfflineClient}
  alias Jido.Lab.Runtime

  @tools ~w(load_skill load_skill_resource read_file edit_file run_shell)

  ai do
    reasoning Jido.AI.Reasoning.ReAct do
      limits do
        tool_rounds(6)
        elapsed_ms(30_000)
      end
    end
  end

  def repair(id, shell) do
    signal = request_signal!(%{input: "$jido Repair and verify the VFS calculator."})

    context = %{
      jido_ai_inference_client: OfflineClient,
      jido_ai_tool_sources: [CalculatorTools.source(id, shell)]
    }

    Runtime.with_agent(__MODULE__, fn agent ->
      with {:ok, result} <- Runtime.call(agent, signal, context: context, timeout: 35_000),
           {:ok, output, tools} <- check_result(result) do
        {:ok, output, tools, signal.type}
      end
    end)
  end

  defp check_result(%{status: :completed, output: output, tool_attempts: attempts}) do
    tools = for %{tool_name: name, status: :ok} <- attempts, do: name

    if tools == @tools and length(attempts) == length(@tools) do
      {:ok, output, tools}
    else
      {:error, {:unexpected_calculator_tools, Enum.map(attempts, &{&1.tool_name, &1.error})}}
    end
  end

  defp check_result(result) do
    failures =
      for %{tool_name: name, status: :error, error: error} <- result.tool_attempts,
          do: {name, error}

    {:error, {:calculator_turn_failed, result.status, result.reason, failures}}
  end
end

defmodule Jido.Lab.CalculatorRepair.OfflineClient do
  @moduledoc false
  @behaviour Jido.AI.InferenceClient

  alias Jido.Lab.CalculatorRepair.CalculatorTools
  alias ReqLLM.{Context, Response, ToolCall}

  @impl true
  def generate_text(model, context, _options) do
    results = context |> Context.to_list() |> Enum.filter(&(&1.role == :tool))
    round = length(results)
    output = get_in(List.last(results) || %{}, [Access.key(:metadata, %{}), :tool_output])

    with {:ok, reason, message} <- next_message(round, output) do
      {:ok,
       %Response{
         id: "calculator-#{round}",
         model: model,
         context: context,
         finish_reason: reason,
         message: message
       }}
    end
  end

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_text do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end

  defp next_message(0, _output), do: tool_call(0, "load_skill", %{name: "jido"})

  defp next_message(1, %{"name" => "jido"}),
    do: tool_call(1, "load_skill_resource", %{name: "jido", path: CalculatorTools.reference()})

  defp next_message(2, %{"path" => _reference}),
    do: tool_call(2, "read_file", %{path: CalculatorTools.path()})

  defp next_message(3, %{"source" => source}) do
    case Enum.find(["left - right", "left * right"], &String.contains?(source, &1)) do
      nil ->
        {:error, :missing_calculator_fault}

      old ->
        tool_call(3, "edit_file", %{
          path: CalculatorTools.path(),
          old_text: old,
          new_text: "left + right"
        })
    end
  end

  defp next_message(4, %{"replacement" => "left + right"}),
    do: tool_call(4, "run_shell", %{command: CalculatorTools.command()})

  defp next_message(5, %{"output" => output}) do
    if output == CalculatorTools.repaired_source() do
      {:ok, :stop,
       Context.assistant(
         "I repaired add/2. Jido Shell read the corrected calculator from Jido VFS."
       )}
    else
      {:error, :calculator_shell_verification_failed}
    end
  end

  defp next_message(round, _output), do: {:error, {:missing_calculator_tool_result, round}}

  defp tool_call(round, name, arguments) do
    call = ToolCall.new("calculator-tool-#{round}", name, Jason.encode!(arguments))
    {:ok, :tool_calls, Context.assistant("", tool_calls: [call])}
  end
end
