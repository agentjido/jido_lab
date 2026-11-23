defmodule Jido.Lab.EveTemplates.EveSoftwareFactoryTemplateTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate, as: Factory

  @moduletag :lab_verification

  test "rejected plan starts no runs and sends no effects" do
    assert {:ok, result} = Factory.exercise("reject")
    assert result.job.status == :plan_rejected
    assert result.job.rounds == 0
    assert result.runs == []
    assert result.pr == []
    assert result.posts == []
    assert result.merges == []
  end

  test "a replacement reviews the staged commit and replay creates one draft pull request" do
    assert {:ok, result} = Factory.exercise("approve")
    assert result.job.status == :published
    assert result.job.issue_id == 99
    assert result.job.rounds == 2
    assert result.job.draft_pr == 100
    assert result.job.candidate == result.job.reviewed
    assert result.job.candidate == result.job.test_commit
    assert result.weak_commit != result.job.candidate
    assert result.producer != result.reviewer
    assert result.test_output == "Setup instructions present"
    assert result.runs == ["weaken documentation test", "patch"]
    assert result.merges == []

    assert [%{draft: true, head: "lab/factory-99", base: "main", body: body}] = result.pr
    assert body =~ "Approved plan: Add setup instructions for issue #99."
    assert body =~ "Reviewed commit: #{result.job.reviewed}"
    assert body =~ "Tested commit: #{result.job.test_commit}"
    assert body =~ result.test_output

    assert [%{room: "C1", thread: "1700000000.000001", text: receipt}] = result.posts
    assert receipt =~ "Draft PR #100 for #{result.job.reviewed}"
  end
end
