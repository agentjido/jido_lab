defmodule Jido.Lab.EveTemplates.EveDataAnalystTemplate do
  use Jido.Lab.Scenario,
    sources: ["../shared/sql_fixture.ex", "seed.sql", "../../../../../priv/lab_sql/run.mjs"]

  alias Jido.AI.InferenceClient.Selection
  alias Jido.Lab.EveTemplates.EveDataAnalystTemplate.{Fixture, Model}
  alias Jido.Lab.EveTemplates.SqlFixture
  alias Jido.Lab.Runtime
  alias ReqLLM.{Context, Response}

  @row_fields %{
    "period" => %{"type" => "string"},
    "account" => %{"type" => "string"},
    "cents" => %{"type" => "integer"}
  }
  @schema %{
    "type" => "object",
    "required" => ["points", "change_cents", "changes"],
    "properties" => %{
      "points" => %{
        "type" => "array",
        "items" => %{
          "type" => "object",
          "required" => ["period", "cents"],
          "properties" => Map.take(@row_fields, ~w(period cents))
        }
      },
      "change_cents" => %{"type" => "integer"},
      "changes" => %{
        "type" => "array",
        "items" => %{
          "type" => "object",
          "required" => ["account", "cents"],
          "properties" => Map.take(@row_fields, ~w(account cents))
        }
      }
    }
  }

  defmodule Worker do
    use Jido.Agent, name: "lab_revenue_chart"

    routes do
      signal_source("/lab/revenue-chart")

      route "lab.revenue_chart.explain", as: :explain do
        action %{}, context: context do
          Jido.Lab.EveTemplates.EveDataAnalystTemplate.explain(context.signal.data.mode)
        end

        state(:unchanged)
        reply("lab.revenue_chart.explained", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "eve-data-analyst-template",
      summary: "Verify an eighteen-month revenue chart and the last change against Postgres.",
      packages: ~w(jido),
      fixture: "Read-only Postgres through PGlite and a scripted model response",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-data-analyst-template"
    }
  end

  @impl true
  def steps, do: [{"Explain and verify the monthly revenue change", &prove/1}]

  def exercise(mode \\ :correct) do
    Runtime.with_agent(Worker, fn agent ->
      case Jido.AgentServer.call(agent, Worker.explain_signal!(%{mode: mode})) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: error}} -> {:error, error}
        {:error, _} = error -> error
      end
    end)
  end

  def explain(mode) do
    with {:ok, results} <- query(),
         {:ok, chart} <- request_chart(results["series"], results["changes"], mode),
         :ok <- verify(chart, results["reference"], results["changes"]) do
      {:ok,
       %{
         points: chart["points"],
         change_cents: chart["change_cents"],
         changes: chart["changes"],
         writes: 0
       }}
    end
  end

  defp query do
    case SqlFixture.run(:postgres, Fixture.seed(), Fixture.queries(), "DELETE FROM recurring") do
      {:ok, %{"write_rejected" => true, "results" => results}} -> {:ok, results}
      {:ok, _result} -> {:error, :database_accepted_write}
      {:error, _reason} = error -> error
    end
  end

  defp request_chart(points, changes, mode) do
    request = %{
      instruction:
        "Return the exact revenue points and explain the last change from the movements.",
      points: points,
      changes: changes
    }

    client = Selection.client!(%{jido_ai_inference_client: Model})
    context = Context.new([Context.user(Jason.encode!(request))])

    with {:ok, response} <-
           client.generate_object("lab:monthly-revenue", context, @schema, fixture: mode) do
      {:ok, Response.object(response)}
    end
  end

  defp verify(chart, reference, changes) do
    [latest, previous | _] = Enum.reverse(reference)
    delta = latest["cents"] - previous["cents"]

    cond do
      chart["points"] != reference -> {:error, :series_mismatch}
      chart["change_cents"] != delta -> {:error, :change_mismatch}
      chart["changes"] != changes -> {:error, :movement_mismatch}
      Enum.sum_by(changes, & &1["cents"]) != delta -> {:error, :movements_do_not_explain_change}
      true -> :ok
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise() do
      chart =
        Enum.map_join(result.points, "\n", fn %{"period" => period, "cents" => cents} ->
          blocks = String.duplicate("█", div(cents, 5_000))
          "#{period}  #{String.pad_trailing(blocks, 34)}  #{cents}"
        end)

      changes =
        Enum.map_join(result.changes, "\n", &"#{&1["account"]}  #{&1["cents"]}")

      {:ok, state,
       [
         {"Monthly revenue in cents", chart},
         {"Change from May to June 2026", "#{result.change_cents} cents"},
         {"Contributing changes in cents", changes},
         {"Database writes", "#{result.writes} accepted. The write probe was rejected."}
       ]}
    end
  end
end
