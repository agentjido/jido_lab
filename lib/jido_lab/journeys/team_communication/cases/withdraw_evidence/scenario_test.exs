defmodule Jido.Lab.Journeys.TeamCommunication.WithdrawEvidenceTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.TeamCommunication.WithdrawEvidence, as: Scenario

  @tag :lab_verification
  test "a restarted conversation uses the current grant and scoped evidence" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    replay = evidence["Restart the conversation and replay the same question"]
    assert replay["Revoked recall count"] == 0
    assert replay["Response inputs"] == []
    assert replay["Rebuilt view"] == "No current evidence is available."
    assert replay["Current view"] =~ "https://example.invalid/instructions/2"
    assert replay["Chat replies"] == 2
    assert evidence["Reject access to the stale Realm copy"]["Granted"] == false
  end
end
