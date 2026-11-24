defmodule Jido.Lab.Journeys.PlanningMonitoring.ContestedSlotTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.PlanningMonitoring.ContestedSlot, as: Scenario

  @tag :lab_verification
  test "two concurrent due signals reserve the original slot once" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Deliver the two due signals concurrently"]["Contested bookings"] == 1
    assert evidence["Reject the approval for the original slot"]["Alternate still waiting"]
    assert evidence["Book the alternate slot"]["Reservations"] == 2
    assert evidence["Replay both due signals and send the receipts"]["Provider events"] == 2
    assert evidence["Replay both due signals and send the receipts"]["Chat receipts"] == 2
  end
end
