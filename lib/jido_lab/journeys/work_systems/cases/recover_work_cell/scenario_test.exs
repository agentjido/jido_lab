defmodule Jido.Lab.Journeys.WorkSystems.RecoverWorkCellTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.WorkSystems.RecoverWorkCell, as: Scenario

  @tag :lab_verification
  test "worker recovery and the budget cut give the same receipts on repeat runs" do
    assert verify() == {40, 60, 0, 2}
    assert verify() == {40, 60, 0, 2}
  end

  defp verify do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    completed = Run.complete(run)
    assert completed.status == :passed, inspect(completed.history, limit: :infinity)
    assert completed.state == nil

    steps = Map.new(completed.history, fn {label, evidence} -> {label, Map.new(evidence)} end)
    recovered = steps["Recover the interrupted worker"]
    waiting = steps["Wait for the updated budget approval"]
    final = steps["Verify the ledger and supplier requests"]

    assert recovered["Recovered artifact"] == steps["Reserve bearings"]["Artifact"]
    assert recovered["Inbox entry"] == steps["Reserve bearings"]["Inbox entry"]
    assert waiting["Supplier requests"] == 1

    {final["Bearings cost"], final["Belts cost"], final["Balance"], final["Supplier requests"]}
  end
end
