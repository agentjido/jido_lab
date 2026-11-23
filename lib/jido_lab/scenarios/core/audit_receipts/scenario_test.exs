defmodule Jido.Lab.AuditReceiptsTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.AuditReceipts
  alias Jido.Lab.AuditReceipts.Fixture

  @moduletag :lab_verification

  test "two fresh agents rebuild identical approved history from repeated log deliveries" do
    assert {:ok, proof} = AuditReceipts.exercise()
    assert proof.cursors == Enum.to_list(1..8)
    assert length(Enum.uniq(proof.signal_ids)) == 8

    assert proof.event_ids == [
             "event-01",
             "event-02",
             "event-01",
             "event-02",
             "event-03",
             "event-04",
             "event-05",
             "event-06"
           ]

    assert proof.first == proof.second

    assert proof.first == %{
             status: "complete",
             duplicates: 2,
             excluded: ["event-04", "event-06"],
             history: [
               %{
                 action_id: "publish-17",
                 revision: "r2",
                 approver: "reviewer-12",
                 approval_event: "event-01",
                 completion_event: "event-02",
                 receipt_id: "receipt-805"
               },
               %{
                 action_id: "export-23",
                 revision: "r7",
                 approver: "reviewer-19",
                 approval_event: "event-03",
                 completion_event: "event-05",
                 receipt_id: "receipt-806"
               }
             ]
           }
  end

  test "different data under an existing event ID rejects the entire projection" do
    [approval | _other] = events = Fixture.deliveries()
    conflict = Map.put(approval, "reviewer", "unrelated-reviewer")

    assert {:ok, proof} = AuditReceipts.exercise(events ++ [conflict])
    assert proof.cursors == Enum.to_list(1..9)
    assert proof.first == proof.second
    assert proof.first == %{status: "conflict", event_id: "event-01", history: []}
  end

  test "an incomplete approval rejects the projection" do
    [approval | remaining] = Fixture.deliveries()
    incomplete = Map.delete(approval, "reviewer")

    assert {:ok, proof} = AuditReceipts.exercise([incomplete | remaining])
    assert proof.first == proof.second
    assert proof.first == %{status: "invalid_event", event_id: "event-01", history: []}
  end

  test "the workbench shows duplicate count and the receipt and approval IDs" do
    assert [
             %{
               "Log deliveries" => 8,
               "Repeated events" => 2,
               "Approved receipts" => "receipt-805, receipt-806",
               "Approval links" => "event-01, event-03",
               "Excluded completions" => "event-04, event-06"
             }
           ] = run_default(AuditReceipts)
  end
end
