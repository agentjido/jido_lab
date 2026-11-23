defmodule Jido.Lab.WorkspaceRepositoryInvestigationTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.WorkspaceRepositoryInvestigation

  @moduletag :lab_verification

  test "answers questions with source lines and lists each new user-visible change" do
    assert [
             %{
               "Source answers" =>
                 "preview_title is defined at reports.ex:2.\nempty_notice is defined at inventory.ex:4."
             },
             %{
               "Changelog" => "- Export reports as CSV.\n- Preview a report before sending it."
             },
             %{
               "Guide results" =>
                 "jobs.md:3 | Ask a worker to prepare the CSV export.\nreports.md:2 | CSV export puts report rows in a file.",
               "Recall" => "2/2",
               "Citation accuracy" => "2/2"
             }
           ] = run_default(WorkspaceRepositoryInvestigation)
  end

  test "a missing or private function produces a failure instead of a guessed citation" do
    for name <- ["publish", "format_line"] do
      assert {:error, %{details: %{function: ^name}}} =
               WorkspaceRepositoryInvestigation.exercise_guide([name])
    end
  end

  test "a search without matches returns no citations" do
    assert {:ok, %{matches: []}} =
             WorkspaceRepositoryInvestigation.exercise_search("inventory of spare keys")
  end
end
