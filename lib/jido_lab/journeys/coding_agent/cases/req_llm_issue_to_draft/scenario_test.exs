defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMIssueToDraftVerification do
  use ExUnit.Case, async: true

  alias Jido.AgentServer
  alias Jido.Lab.{Run, Runtime}
  alias Jido.Lab.Journeys.CodingAgent.DeliveryFixture
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMIssueToDraft, as: Scenario
  alias Jido.Signal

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

    first_trace = Map.fetch!(traces, 0)
    assert Enum.map(first_trace.calls, & &1.name) == ["Realm.read_revision"]

    issue = steps["Receive the issue and propose the patch"]
    current = steps["Propose the fix on the current revision"]
    failed = steps["Run the baseline check"]
    blocked = steps["Block publication after a failed check"]
    stale = steps["Reject the approval for the older revision"]
    applied = steps["Apply the approved patch and record the commit"]
    passed = steps["Run the fixed check for the candidate"]
    reviewed = steps["Approve the checked commit in review"]
    draft = steps["Publish the review-ready draft"]
    replay = steps["Replay publication"]

    assert issue["Input signal"] == "coding.issue.received"
    assert issue["Inference"] == "Offline fixture"
    assert is_binary(issue["Model request"]) and is_binary(current["Model request"])
    refute issue["Model request"] == current["Model request"]
    assert issue["Task ID"] == draft["Task ID"]
    assert issue["Patch ID"] != applied["Applied patch"]
    assert blocked["Connector create calls"] == 0
    assert stale["Older approval"] == "Rejected"
    assert stale["Connector create calls"] == 0
    assert failed["Checked commit"] != passed["Checked commit"]
    assert failed["Realm run ID"] != passed["Realm run ID"]
    assert applied["Applied revision"] == passed["Checked revision"]
    assert current["Base revision"] == applied["Approved base revision"]
    assert current["Proposal digest"] == passed["Checked revision"]
    assert current["Proposal digest"] == reviewed["Reviewed source digest"]
    assert current["Proposal digest"] == draft["Published source digest"]
    refute issue["Proposal digest"] == draft["Published source digest"]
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

  @tag :lab_verification
  test "a task cannot be reassigned by a GitHub event with the same task ID" do
    entry = Map.merge(Scenario.definition(), %{module: Scenario, fields: []})
    assert {:ok, initial} = Run.start(entry, %{})

    try do
      assert %{status: :running, traces: %{0 => trace}} = Run.step(initial)
      agent = initial.state.agent
      %{agent: %{state: before}} = AgentServer.snapshot(agent)

      for data <- [
            %{trace.input | repo: "other/req_llm"},
            put_in(trace.input, [:issue, :number], trace.input.issue.number + 1)
          ] do
        signal = Signal.new!(trace.signal_type, data, source: "/lab/connect/github")

        assert {:error, %{details: %{reason: :task_issue_conflict}}} = Runtime.call(agent, signal)
        assert %{agent: %{state: ^before}} = AgentServer.snapshot(agent)
      end
    after
      Run.stop(initial)
    end
  end

  @tag :lab_verification
  test "the first issue must belong to the repository configured for the work Realm" do
    entry = Map.merge(Scenario.definition(), %{module: Scenario, fields: []})
    assert {:ok, initial} = Run.start(entry, %{})

    try do
      agent = initial.state.agent
      %{agent: %{state: before}} = AgentServer.snapshot(agent)
      assert {:ok, issue} = DeliveryFixture.issue()

      data =
        issue
        |> Map.take([:repo, :action, :issue])
        |> Map.merge(%{repo: "other/req_llm", task_id: initial.state.task_id})

      signal = Signal.new!("coding.issue.received", data, source: "/lab/connect/github")

      assert {:error, %{details: %{reason: :issue_repository_mismatch}}} =
               Runtime.call(agent, signal)

      assert %{agent: %{state: ^before}} = AgentServer.snapshot(agent)
      assert %{status: :running, next: 1} = Run.step(initial)
    after
      Run.stop(initial)
    end
  end
end
