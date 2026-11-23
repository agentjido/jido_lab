defmodule Jido.Lab.EveTemplates.EveDataAnalystTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.EveTemplates.EveDataAnalystTemplate

  @moduletag :lab_verification

  test "the workbench plots all eighteen reference points and reports the exact change" do
    assert [
             %{
               "Monthly revenue in cents" => chart,
               "Change from May to June 2026" => "20000 cents",
               "Contributing changes in cents" => "Expansion  50000\nLegacy  -30000",
               "Database writes" => "0 accepted. The write probe was rejected."
             }
           ] = run_default(EveDataAnalystTemplate)

    plotted =
      chart
      |> String.split("\n")
      |> Enum.map(fn line ->
        [period, bar, value] = String.split(line)
        {period, String.length(bar), String.to_integer(value)}
      end)

    assert plotted == [
             {"2025-01", 26, 130_000},
             {"2025-02", 26, 130_000},
             {"2025-03", 26, 130_000},
             {"2025-04", 26, 130_000},
             {"2025-05", 26, 130_000},
             {"2025-06", 26, 130_000},
             {"2025-07", 30, 150_000},
             {"2025-08", 30, 150_000},
             {"2025-09", 30, 150_000},
             {"2025-10", 30, 150_000},
             {"2025-11", 30, 150_000},
             {"2025-12", 30, 150_000},
             {"2026-01", 30, 150_000},
             {"2026-02", 30, 150_000},
             {"2026-03", 30, 150_000},
             {"2026-04", 30, 150_000},
             {"2026-05", 30, 150_000},
             {"2026-06", 34, 170_000}
           ]
  end

  test "the grader rejects a wrong period label and a wrong change" do
    assert {:error, %Jido.Error.ExecutionError{details: %{reason: :series_mismatch}}} =
             EveDataAnalystTemplate.exercise(:wrong_label)

    assert {:error, %Jido.Error.ExecutionError{details: %{reason: :change_mismatch}}} =
             EveDataAnalystTemplate.exercise(:wrong_change)
  end
end
