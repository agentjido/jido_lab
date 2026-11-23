defmodule Jido.Lab.OfficeImports do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../office_imports.ex"]

  alias Jido.Lab.Journeys.DocumentWork.Agent

  alias Jido.Lab.ScriptedReview

  @table "Owner\tDue\tCount\tDone\n Lee \t2026-12-01\t 3\t YES\n Sam\t2026-12-03\t0 \tno\n"
  @email """
  Subject: Training schedule

  Start: 2026-12-01T09:30:00+05:30
  Start: 2026-12-01T09:30:00+00:00
  Start: 2026-12-01T20:15:00-08:00
  """

  @impl true
  def definition do
    %{
      id: "office-imports",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.office_imports.clean")
      },
      summary: "Normalize tab-separated rows and meeting dates carried in email text.",
      packages: ~w(jido),
      fixture: "Local table and meeting notice fixtures with scripted evidence review"
    }
  end

  @impl true
  def steps do
    [
      {"Clean the exported table", &prove_table/1},
      {"Normalize the forwarded meeting times", &prove_calendar/1}
    ]
  end

  def exercise(:table, text), do: call(Agent.clean_signal!(%{text: text}))
  def exercise(:calendar, text), do: call(Agent.calendar_signal!(%{text: text}))
  def fixtures, do: %{table: @table, calendar: @email}

  defp call(signal) do
    Agent.with_fixture(fn agent ->
      case Jido.AgentServer.call(agent, signal) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  defp prove_table(state) do
    with {:ok, %{rows: rows}} <- exercise(:table, @table),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the owners, dates, integer counts, and Boolean completion values.",
             rows,
             "Both exported rows have the required normalized fields."
           ) do
      list = Enum.map_join(rows, "\n", &"#{&1.owner} | #{&1.due} | #{&1.count} | #{&1.done}")
      {:ok, state, [{"Normalized rows", list}, {"Scripted model review", review}]}
    end
  end

  defp prove_calendar(state) do
    with {:ok, %{dates: dates}} <- exercise(:calendar, @email),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the UTC times and the date rollover on the third entry.",
             dates,
             "All three UTC times preserve the original meeting instants."
           ) do
      {:ok, state,
       [{"UTC start times", Enum.join(dates, "\n")}, {"Scripted model review", review}]}
    end
  end
end
