defmodule Jido.Lab.DuplicateIssueFinderTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.DuplicateIssueFinder

  @moduletag :lab_verification

  test "finds all labeled duplicates within five ranked results" do
    assert [
             %{
               "CSV export inserts blank rows" =>
                 "E-101, E-102, E-103, E-104, E-105 (recall 2/2)",
               "Reset password link expires" => "A-201, A-202, A-206, A-203, A-204 (recall 2/2)"
             }
           ] = run_default(DuplicateIssueFinder)
  end

  test "an unrelated query returns no issues" do
    assert {:ok, []} = DuplicateIssueFinder.exercise("printer connectivity")
  end
end
