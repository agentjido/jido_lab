defmodule Jido.Lab.Journeys.IncidentResponse.TransferActiveIncidentTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.IncidentResponse.TransferActiveIncident, as: Scenario

  @tag :lab_verification
  test "only the new owner's approved evidence can queue remediation" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    steps = Map.new(result.history, fn {label, evidence} -> {label, Map.new(evidence)} end)
    assert steps["Deliver the delayed report"]["Archived revision"] == 1
    assert steps["Reject the former owner's approval"]["Remediation requests"] == 0
    assert steps["Replay the approved remediation"]["Remediation requests"] == 1
    assert steps["Replay the approved remediation"]["Handover receipts"] == 1
  end
end
