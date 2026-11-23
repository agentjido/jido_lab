defmodule Jido.Lab.AshCaseIssueTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.AshCaseIssue

  @moduletag :lab_verification

  test "an eligible case publishes once and a replacement worker links no second GitHub issue" do
    assert {:ok, result} = AshCaseIssue.exercise()
    assert result.notification == "lab.case.eligible"
    assert result.original == %{disposition: "created", issue_id: 73}
    assert result.replay == %{disposition: "already linked", issue_id: 73}
    assert result.saved_issue_id == 73

    assert result.writes == [
             %{title: "Export column is missing", body: "Source case #{result.case_id}"}
           ]
  end
end
