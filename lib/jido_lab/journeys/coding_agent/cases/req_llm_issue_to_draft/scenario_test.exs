defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMIssueToDraftVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMIssueToDraft, as: Scenario

  @tag :lab_verification
  test "one task carries the approved change, passing Realm check, and review to a captured draft" do
    entry = Map.merge(Scenario.definition(), %{module: Scenario, fields: []})
    assert {:ok, run} = Run.start(entry, %{})
    assert %{status: :passed, state: nil, history: history, traces: traces} = Run.complete(run)
    steps = Map.new(history, fn {label, values} -> {label, Map.new(values)} end)
    trace_rows = Map.values(traces)

    assert length(trace_rows) == length(Scenario.steps())
    assert Enum.uniq_by(trace_rows, & &1.trace_id) |> length() == 1
    assert Enum.uniq_by(trace_rows, & &1.turn.id) |> length() == length(trace_rows)

    issue = steps["Receive the issue and propose the patch"]
    failed = steps["Run the baseline check"]
    blocked = steps["Block publication after a failed check"]
    stale = steps["Reject the approval for the older revision"]
    applied = steps["Apply the approved patch and record the commit"]
    passed = steps["Run the fixed check for the candidate"]
    reviewed = steps["Approve the checked commit in review"]
    draft = steps["Publish the review-ready draft"]
    replay = steps["Replay publication"]

    assert issue["Input signal"] == "coding.issue.received"
    assert issue["Task ID"] == draft["Task ID"]
    assert issue["Patch ID"] != applied["Applied patch"]
    assert blocked["Connector create calls"] == 0
    assert stale["Older approval"] == "Rejected"
    assert stale["Connector create calls"] == 0
    assert failed["Checked commit"] != passed["Checked commit"]
    assert failed["Realm run ID"] != passed["Realm run ID"]
    assert applied["Applied revision"] == passed["Checked revision"]
    assert applied["Candidate commit"] == passed["Checked commit"]
    assert passed["Checked commit"] == reviewed["Reviewed commit"]
    assert passed["Checked commit"] == draft["Draft head commit"]
    assert passed["Realm run ID"] == draft["Realm run ID"]
    assert reviewed["Review ID"] == draft["Review ID"]
    assert draft["Draft pull request"] == replay["Draft pull request"]
    assert replay["Connector create calls"] == 1
    refute File.exists?(run.state.git.root)
    refute Process.alive?(run.state.agent)
    refute Process.alive?(run.state.journal)
  end
end
