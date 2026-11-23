defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMNamedRealmCheckVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMNamedRealmCheck, as: Scenario

  @tag :stress
  @tag timeout: 240_000
  test "the fixed check fails on weakened tests and rejects an older source reference" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(history, fn {step, values} -> {step, Map.new(values)} end)
    baseline = evidence["Run the check on the broken source"]
    weakened = evidence["Run the same acceptance suite"]
    passed = evidence["Record the passing source reference"]
    stale = evidence["Reject the old source reference"]
    current = evidence["Check the current source"]

    assert baseline["Check output"] == "Regression checks: 2/3 passed"
    assert weakened["Check output"] == baseline["Check output"]
    assert weakened["Checked file revision"] == baseline["Checked file revision"]
    assert weakened["Checked source"] != baseline["Checked source"]
    assert passed["Check output"] == "Regression checks: 3/3 passed"
    assert stale["Old reference"] == "Rejected"
    assert stale["Stale source"] == passed["Checked source"]
    assert current["Checked file revision"] == passed["Current file revision"]
    assert current["Checked source"] != passed["Checked source"]
    assert current["Realm run"] != passed["Realm run"]
    refute Process.alive?(session)
  end
end
