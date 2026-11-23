defmodule Jido.Lab.EveTemplates.EveDataAgentTemplate do
  use Jido.Lab.Scenario,
    sources: [
      "../shared/sql_fixture.ex",
      "seed.sql",
      "models/dim_customers.sql",
      "models/fct_orders.sql",
      "models/fct_payments.sql",
      "../../../../../priv/lab_sql/run.mjs"
    ]

  alias Jido.AI.InferenceClient.Selection
  alias Jido.Lab.EveTemplates.EveDataAgentTemplate.{Fixture, Model}
  alias Jido.Lab.EveTemplates.SqlFixture
  alias Jido.Lab.Runtime
  alias ReqLLM.{Context, Response}

  @plan_schema %{
    "type" => "object",
    "required" => ["queries"],
    "properties" => %{
      "queries" => %{
        "type" => "array",
        "minItems" => 20,
        "maxItems" => 20,
        "items" => %{
          "type" => "object",
          "required" => ["id", "metric"],
          "properties" => %{"id" => %{"type" => "string"}, "metric" => %{"type" => "string"}}
        }
      }
    }
  }

  defmodule Worker do
    use Jido.Agent, name: "lab_dbt_questions"

    routes do
      signal_source("/lab/data-questions")

      route "lab.data_questions.answer", as: :answer do
        action %{}, context: context do
          Jido.Lab.EveTemplates.EveDataAgentTemplate.answer(context.signal.data.mode)
        end

        state(:unchanged)
        reply("lab.data_questions.answered", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "eve-data-agent-template",
      summary: "Grade twenty model choices and DuckDB answers against independent SQL.",
      packages: ~w(jido),
      fixture: "Three dbt models, read-only DuckDB, and scripted query selection",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/eve-data-agent-template"
    }
  end

  @impl true
  def steps, do: [{"Answer and grade twenty business questions", &prove/1}]

  def exercise(mode \\ :with_mismatches) do
    Runtime.with_agent(Worker, fn agent ->
      case Jido.AgentServer.call(agent, Worker.answer_signal!(%{mode: mode})) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: error}} -> {:error, error}
        {:error, _} = error -> error
      end
    end)
  end

  def answer(mode) do
    questions = Fixture.questions()

    request = %{
      instruction: "Use the documented model to select an approved metric for each question.",
      documentation: Fixture.documentation(),
      questions: questions,
      metric_choices: Fixture.metric_choices()
    }

    client = Selection.client!(%{jido_ai_inference_client: Model})
    context = Context.new([Context.user(Jason.encode!(request))])

    with {:ok, response} <-
           client.generate_object("lab:dbt-questions", context, @plan_schema, fixture: mode),
         {:ok, plans} <- validate_plan(Response.object(response), questions),
         {:ok, answers} <- read_and_grade(plans, Fixture.references()) do
      mismatches = Enum.reject(answers, &correct?/1)

      {:ok,
       %{
         answers: answers,
         correct: length(answers) - length(mismatches),
         mismatches: mismatches,
         writes: 0
       }}
    end
  end

  defp validate_plan(%{"queries" => choices}, questions) when is_list(choices) do
    ids = Enum.map(questions, & &1.id)
    planned_ids = for %{"id" => id, "metric" => _} <- choices, do: id

    if length(choices) == length(ids) and Enum.sort(ids) == Enum.sort(planned_ids) do
      Enum.reduce_while(choices, {:ok, %{}}, fn %{"id" => id, "metric" => metric},
                                                {:ok, result} ->
        case Fixture.metric(metric) do
          {:ok, metric} -> {:cont, {:ok, Map.put(result, id, metric)}}
          {:error, _} = error -> {:halt, error}
        end
      end)
    else
      {:error, :query_plan_does_not_cover_questions}
    end
  end

  defp validate_plan(_object, _questions), do: {:error, :invalid_query_plan}

  defp read_and_grade(plans, references) do
    planned = Enum.map(plans, fn {id, metric} -> {"model:#{id}", metric.sql} end)
    reference = Enum.map(references, &{"reference:#{&1.id}", &1.sql})

    with {:ok, %{"write_rejected" => true, "unchanged" => true, "results" => results}} <-
           SqlFixture.run(:duckdb, Fixture.seed(), planned ++ reference, "DELETE FROM raw.orders") do
      answers =
        for item <- references do
          %{
            id: item.id,
            model: Map.fetch!(plans, item.id).model,
            value: value!(results, "model:#{item.id}"),
            expected_model: item.model,
            expected_value: value!(results, "reference:#{item.id}")
          }
        end

      {:ok, answers}
    else
      {:ok, _} -> {:error, :database_write_or_fixture_changed}
      {:error, _} = error -> error
    end
  end

  defp value!(results, id) do
    [%{"value" => value}] = Map.fetch!(results, id)
    value
  end

  defp correct?(answer),
    do: answer.model == answer.expected_model and answer.value == answer.expected_value

  defp prove(state) do
    with {:ok, result} <- exercise() do
      mismatches =
        Enum.map_join(result.mismatches, "\n", fn item ->
          "#{item.id} | #{item.model} #{item.value} | expected #{item.expected_model} #{item.expected_value}"
        end)

      {:ok, state,
       [
         {"Score", "#{result.correct} / #{length(result.answers)}"},
         {"Mismatches", mismatches},
         {"Database writes", "#{result.writes} accepted. The write probe was rejected."}
       ]}
    end
  end
end
