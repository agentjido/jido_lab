defmodule Jido.Lab.Journeys.IncidentResponse.TransferActiveIncidentTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.IncidentResponse.TransferActiveIncident, as: Scenario

  @tag :lab_verification
  test "only the new owner's approved evidence can queue remediation" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    %{database: database, gateway: gateway, agent: coordinator} = run.state
    assert Enum.all?([database, gateway, coordinator], &Process.alive?/1)
    result = Run.complete(run)
    refute Enum.any?([database, gateway, coordinator], &Process.alive?/1)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    assert Enum.map(result.traces[1].actions, & &1.name) ==
             ~w(request_specialist_report request_specialist_report)

    assert [database_report, gateway_report] = result.traces[1].turn.reply.data.reports
    assert database_report["component"] == "database"
    assert gateway_report["component"] == "gateway"
    assert is_binary(gateway_report["assessment_request"])
    assert gateway_report["assessment"] =~ "revision 1"

    assert Enum.map(result.traces[5].actions, & &1.name) ==
             ~w(collect_incident_evidence stage_approval_artifact)

    steps = Map.new(result.history, fn {label, evidence} -> {label, Map.new(evidence)} end)

    assert steps["Collect parallel specialist reports"][
             "Database report received through topology"
           ]

    assert steps["Transfer to the night shift"]["Gateway member retired"]
    assert steps["Transfer to the night shift"]["Database member still active"]
    assert steps["Deliver the delayed report"]["Archived revision"] == 1

    assert steps["Deliver the delayed report"]["Archived assessment request"] ==
             gateway_report["assessment_request"]

    assert [_, _] = steps["Stage the current evidence"]["Current assessment requests"]
    assert steps["Replay the evidence stage"]["Original approval wait retained"]
    assert steps["Reject a changed report for the same revision"]["Changed report refused"]
    assert steps["Reject a report for a future revision"]["Archived revision retained"]
    assert steps["Reject the former owner's approval"]["Remediation requests"] == 0
    assert steps["Reject the current approval from a different actor"]["Approval still waiting"]
    assert steps["Replay the approved remediation"]["Remediation requests"] == 1
    assert steps["Replay the approved remediation"]["Handover receipts"] == 1
  end
end
