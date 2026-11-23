defmodule Jido.Lab.EveTemplates.EveLlmCouncilTemplate do
  use Jido.Lab.Scenario

  alias Jido.Lab.Runtime
  alias __MODULE__.{Benchmark, Fixture, Grader}

  @budget 1_000

  @impl true
  def definition do
    %{
      id: "eve-llm-council-template",
      primary_agent: %{
        module: Jido.Lab.EveTemplates.EveLlmCouncilTemplate.Benchmark,
        file: "council.ex",
        focus: "defmodule Jido.Lab.EveTemplates.EveLlmCouncilTemplate.Benchmark do"
      },
      summary:
        "Compare four parallel model workers and a judge with a single model at the same cost cap.",
      packages: ~w(jido jido_ai),
      fixture: "Six scripted models, a fixed answer key, and real elapsed time",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-llm-council-template"
    }
  end

  @impl true
  def steps, do: [{"Run both approaches and grade their answers", &prove/1}]

  def exercise(budget \\ @budget) do
    Runtime.with_agent(Benchmark, fn agent ->
      Fixture.questions()
      |> Enum.reduce_while({:ok, []}, fn question, {:ok, reports} ->
        case compare(agent, question, budget) do
          {:ok, report} -> {:cont, {:ok, [report | reports]}}
          {:error, _reason} = error -> {:halt, error}
        end
      end)
      |> case do
        {:ok, reports} -> {:ok, Enum.reverse(reports)}
        {:error, _reason} = error -> error
      end
    end)
  end

  defp compare(agent, {id, question}, budget) do
    council = Benchmark.council_signal!(%{question: question, cap: div(budget, 5)})
    single = Benchmark.single_signal!(%{question: question, cap: budget})

    with {:ok, %{members: members, judge: judge}, council_elapsed} <- timed_call(agent, council),
         {:ok, single_result, single_elapsed} <- timed_call(agent, single) do
      council_cost = Enum.sum(Enum.map(members, & &1.value.cost)) + judge.cost

      {:ok,
       %{
         id: id,
         question: question,
         budget: budget,
         reference: Grader.reference(id),
         members: Enum.map(members, & &1.value.answer),
         council: grade(id, judge.answer, council_cost, council_elapsed),
         single: grade(id, single_result.answer, single_result.cost, single_elapsed)
       }}
    end
  end

  defp timed_call(agent, signal) do
    started = System.monotonic_time(:microsecond)
    context = %{jido_ai_inference_client: Fixture}

    case Jido.AgentServer.call(agent, signal, context: context) do
      {:ok, %{status: :committed, reply: %{data: result}}} ->
        {:ok, result, System.monotonic_time(:microsecond) - started}

      {:ok, %{status: :failed, error: error}} ->
        {:error, error}

      {:error, _reason} = error ->
        error
    end
  end

  defp grade(id, answer, cost, elapsed),
    do: %{
      answer: answer,
      correct?: Grader.correct?(id, answer),
      cost: cost,
      elapsed_us: elapsed
    }

  defp prove(state) do
    with {:ok, reports} <- exercise() do
      {:ok, state,
       [
         {"Cost cap", "1000 µUSD per question for each approach"},
         {"Parts in six kits", comparison(Enum.find(reports, &(&1.id == :kits)))},
         {"Liters remaining", comparison(Enum.find(reports, &(&1.id == :tank)))},
         {"Independent scores",
          "Council #{score(reports, :council)} · Single #{score(reports, :single)}"}
       ]}
    end
  end

  defp comparison(report) do
    "Reference answer #{report.reference}\n" <>
      result_line("Council", report.council) <> "\n" <> result_line("Single model", report.single)
  end

  defp result_line(name, result) do
    correctness = if result.correct?, do: "correct", else: "incorrect"
    "#{name} #{result.answer} · #{correctness} · #{result.elapsed_us} µs · #{result.cost} µUSD"
  end

  defp score(reports, branch),
    do: "#{Enum.count(reports, & &1[branch].correct?)}/#{length(reports)}"
end
