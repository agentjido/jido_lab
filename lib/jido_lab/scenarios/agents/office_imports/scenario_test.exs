defmodule Jido.Lab.OfficeImportsTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.OfficeImports

  @moduletag :lab_verification

  test "normalizes table values and rolls dates over when converting to UTC" do
    assert [
             %{"Normalized rows" => "Lee | 2026-12-01 | 3 | true\nSam | 2026-12-03 | 0 | false"},
             %{
               "UTC start times" =>
                 "2026-12-01T04:00:00Z\n2026-12-01T09:30:00Z\n2026-12-02T04:15:00Z"
             }
           ] = run_default(OfficeImports)

    assert {:ok,
            %{
              rows: [
                %{owner: "Lee", due: ~D[2026-12-01], count: 3, done: true},
                %{owner: "Sam", due: ~D[2026-12-03], count: 0, done: false}
              ]
            }} =
             OfficeImports.exercise(:table, OfficeImports.fixtures().table)
  end

  test "rejects an invalid count and a meeting without an explicit UTC offset" do
    table = "Owner\tDue\tCount\tDone\nLee\t2026-12-01\tthree\tyes"
    assert {:error, %{details: %{entry: 2}}} = OfficeImports.exercise(:table, table)

    assert {:error, %{details: %{entry: 1}}} =
             OfficeImports.exercise(:calendar, "Start: 2026-12-01T09:30:00")
  end
end
