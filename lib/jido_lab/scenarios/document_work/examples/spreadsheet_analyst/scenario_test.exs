defmodule Jido.Lab.SpreadsheetAnalystTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.SpreadsheetAnalyst

  @moduletag :lab_verification

  test "returns ten known numeric answers with their reference cells" do
    assert [%{"Workbook answers" => answers}] = run_default(SpreadsheetAnalyst)

    assert String.split(answers, "\n") == [
             "January | Revenue!B2 | 12500",
             "February | Revenue!B3 | 13200",
             "March | Revenue!B4 | 14050",
             "April | Revenue!B5 | 13900",
             "May | Revenue!B6 | 14700",
             "June | Revenue!B7 | 15300",
             "July | Revenue!B8 | 15800",
             "August | Revenue!B9 | 16450",
             "September | Revenue!B10 | 16900",
             "October | Revenue!B11 | 17400"
           ]
  end

  test "rejects a title cell and a missing cell" do
    assert {:error, %{details: %{cells: ["Revenue!B1", "Revenue!B12"]}}} =
             SpreadsheetAnalyst.exercise(["Revenue!B1", "Revenue!B12"])
  end
end
