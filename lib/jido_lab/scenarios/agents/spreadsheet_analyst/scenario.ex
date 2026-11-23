defmodule Jido.Lab.SpreadsheetAnalyst do
  use Jido.Lab.Scenario

  import SweetXml
  alias Jido.Lab.{Runtime, ScriptedReview}

  @workbook Path.join(__DIR__, "revenue.xlsx")
  @external_resource @workbook
  @xlsx File.read!(@workbook)
  @worksheet ~c"xl/worksheets/sheet1.xml"
  @workbook_xml ~c"xl/workbook.xml"

  @requests Enum.zip(
              ~w(January February March April May June July August September October),
              Enum.map(2..11, &"Revenue!B#{&1}")
            )

  defmodule Agent do
    use Jido.Agent, name: "lab_spreadsheet_analyst"

    routes do
      signal_source("/lab/spreadsheet-analyst")

      route "lab.spreadsheet_analyst.answer", as: :answer do
        action %{cells: cells},
          schema: Jido.Joi.object(%{cells: Jido.Joi.list(Jido.Joi.string())}) do
          Jido.Lab.SpreadsheetAnalyst.answer(cells)
        end

        state(:unchanged)
        reply("lab.spreadsheet_analyst.answered", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "spreadsheet-analyst",
      primary_agent: %{
        module: Jido.Lab.SpreadsheetAnalyst.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Answer ten questions from a local workbook with exact cell citations.",
      packages: ~w(jido),
      fixture: "Synthetic XLSX workbook and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Read ten monthly revenue cells", &prove/1}]

  def exercise(cells) do
    Runtime.with_agent(Agent, fn agent ->
      case Jido.AgentServer.call(agent, Agent.answer_signal!(%{cells: cells})) do
        {:ok, %{status: :committed, reply: %{data: %{answers: answers}}}} -> {:ok, answers}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  def answer(requests) do
    with {:ok, entries} <-
           :zip.extract(@xlsx, [:memory, {:file_list, [@workbook_xml, @worksheet]}]),
         %{@workbook_xml => workbook, @worksheet => sheet} <- Map.new(entries) do
      name = xpath(workbook, ~x"//*[local-name()='sheet']/@name"s)

      cells =
        sheet
        |> xpath(
          ~x"//*[local-name()='c'][@t='n']"l,
          ref: ~x"./@r"s,
          value: ~x"./*[local-name()='v']/text()"i
        )
        |> Map.new(&{"#{name}!#{&1.ref}", &1.value})

      case Enum.split_with(requests, &Map.has_key?(cells, &1)) do
        {valid, []} ->
          {:ok, %{answers: Enum.map(valid, &%{cell: &1, value: Map.fetch!(cells, &1)})}}

        {_, missing} ->
          {:error, Jido.Error.execution_error("Workbook cell unavailable", cells: missing)}
      end
    else
      other -> {:error, Jido.Error.execution_error("Workbook cannot be read", reason: other)}
    end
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
