defmodule Jido.Lab.SpreadsheetAnalyst do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../spreadsheet.ex"]

  alias Jido.Lab.Journeys.DocumentWork.Agent

  alias Jido.Lab.ScriptedReview

  @workbook Path.join(__DIR__, "revenue.xlsx")
  @external_resource @workbook
  @xlsx File.read!(@workbook)

  @requests Enum.zip(
              ~w(January February March April May June July August September October),
              Enum.map(2..11, &"Revenue!B#{&1}")
            )

  @impl true
  def definition do
    %{
      id: "spreadsheet-analyst",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.spreadsheet_analyst.answer")
      },
      summary: "Answer ten questions from a local workbook with exact cell citations.",
      packages: ~w(jido),
      fixture: "Synthetic XLSX workbook and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Read ten monthly revenue cells", &prove/1}]

  def exercise(cells) do
    Agent.with_fixture(fn agent ->
      case Jido.AgentServer.call(agent, Agent.answer_signal!(%{cells: cells}),
             context: %{workbook: @xlsx}
           ) do
        {:ok, %{status: :committed, reply: %{data: %{answers: answers}}}} -> {:ok, answers}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  defp prove(state) do
    with {:ok, answers} <- exercise(Enum.map(@requests, &elem(&1, 1))),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the ten monthly revenue answers refer to their numeric cells.",
             answers,
             "All ten values have their source cell references."
           ) do
      report =
        Enum.zip_with(@requests, answers, fn {month, _}, answer ->
          "#{month} | #{answer.cell} | #{answer.value}"
        end)

      {:ok, state,
       [{"Workbook answers", Enum.join(report, "\n")}, {"Scripted model review", review}]}
    end
  end
end
