defmodule Jido.Lab.OfficeImports do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}

  @table "Owner\tDue\tCount\tDone\n Lee \t2026-12-01\t 3\t YES\n Sam\t2026-12-03\t0 \tno\n"
  @email """
  Subject: Training schedule

  Start: 2026-12-01T09:30:00+05:30
  Start: 2026-12-01T09:30:00+00:00
  Start: 2026-12-01T20:15:00-08:00
  """

  defmodule Agent do
    use Jido.Agent, name: "lab_office_imports"

    routes do
      signal_source("/lab/office-imports")

      route "lab.office_imports.clean", as: :clean do
        action %{text: text}, schema: Jido.Joi.object(%{text: Jido.Joi.string()}) do
          Jido.Lab.OfficeImports.clean_table(text)
        end

        state(:unchanged)
        reply("lab.office_imports.cleaned", from: output())
      end

      route "lab.office_imports.calendar", as: :calendar do
        action %{text: text}, schema: Jido.Joi.object(%{text: Jido.Joi.string()}) do
          Jido.Lab.OfficeImports.normalize_calendar(text)
        end

        state(:unchanged)
        reply("lab.office_imports.normalized", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "office-imports",
      primary_agent: %{
        module: Jido.Lab.OfficeImports.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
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

  def clean_table(text) do
    case String.split(text, "\n", trim: true) do
      ["Owner\tDue\tCount\tDone" | lines] ->
        with {:ok, rows} <- parse_lines(lines, 2, &parse_row/1), do: {:ok, %{rows: rows}}

      _ ->
        {:error, Jido.Error.execution_error("Unexpected table header")}
    end
  end

  defp parse_row(line) do
    with [owner, due, count, status] <- line |> String.split("\t") |> Enum.map(&String.trim/1),
         true <- owner != "",
         {:ok, date} <- Date.from_iso8601(due),
         {count, ""} when count >= 0 <- Integer.parse(count),
         {:ok, done} <- boolean(String.downcase(status)) do
      {:ok, %{owner: owner, due: date, count: count, done: done}}
    else
      _ -> :invalid
    end
  end

  defp boolean("yes"), do: {:ok, true}
  defp boolean("no"), do: {:ok, false}
  defp boolean(_), do: :invalid

  def normalize_calendar(text) do
    starts = for "Start: " <> timestamp <- String.split(text, "\n"), do: timestamp
    with {:ok, dates} <- parse_lines(starts, 1, &parse_date/1), do: {:ok, %{dates: dates}}
  end

  defp parse_date(text) do
    case DateTime.from_iso8601(text) do
      {:ok, date, _offset} -> {:ok, DateTime.to_iso8601(date)}
      {:error, _} -> :invalid
    end
  end

  defp parse_lines(lines, start, parse) do
    Enum.reduce_while(Enum.with_index(lines, start), {:ok, []}, fn {line, number},
                                                                   {:ok, values} ->
      case parse.(line) do
        {:ok, value} ->
          {:cont, {:ok, [value | values]}}

        :invalid ->
          {:halt, {:error, Jido.Error.execution_error("Invalid imported entry", entry: number)}}
      end
    end)
    |> case do
      {:ok, values} -> {:ok, Enum.reverse(values)}
      {:error, _} = error -> error
    end
  end

  defp call(signal) do
    Runtime.with_agent(Agent, fn agent ->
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
