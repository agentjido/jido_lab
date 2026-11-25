defmodule Jido.Lab.Journeys.WorkSystems.RecoverWorkCellTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.{Run, Runtime}
  alias Jido.Lab.Journeys.WorkSystems.RecoverWorkCell, as: Scenario
  alias Jido.Lab.Journeys.WorkSystems.Store
  alias Jido.Signal

  @tag :lab_verification
  test "worker recovery and the budget cut give the same receipts on repeat runs" do
    assert verify() == {40, 60, 0, 2}
    assert verify() == {40, 60, 0, 2}
  end

  @tag :lab_verification
  test "a changed cell binding cannot send a reservation to a different item" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{})

    try do
      state = run.state

      services = %{
        state.services
        | cells: Map.put(state.services.cells, "bearings", state.services.cells["belts"])
      }

      signal =
        Signal.new!("stockroom.reserve", %{item: "bearings", cost: 40}, source: "/lab/stockroom")

      assert {:error, %{details: %{reason: :stockroom_cell_changed}}} =
               Runtime.call(state.agent, signal, context: %{stockroom_services: services})

      assert {:ok, %{entries: [], reserved: 0}} = Store.ledger(state.id)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "a missing queued cell prevents partial worker recovery" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{})

    try do
      assert %{status: :running, next: 3, state: state} =
               run |> Run.step() |> Run.step() |> Run.step()

      bearings = state.services.cells["bearings"].id
      registry = Keyword.fetch!(state.services.options, :registry)
      assert Registry.lookup(registry, bearings) == []

      services = update_in(state.services, [:cells], &Map.delete(&1, "belts"))
      signal = Signal.new!("stockroom.recover", %{}, source: "/lab/stockroom")

      assert {:error, _} =
               Runtime.call(state.agent, signal, context: %{stockroom_services: services})

      assert Registry.lookup(registry, bearings) == []
      assert Elixir.Agent.get(state.journal, & &1) == []
    after
      Run.stop(run)
    end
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
    assert steps["Reopen the stockroom ledger before recovery"]["Restored budget"] == 60
    assert steps["Reopen the stockroom ledger before recovery"]["Inbox entries"] == 2
    assert waiting["Supplier requests"] == 1
    assert waiting["Quote budget revision"] == 1
    assert waiting["Budget revision"] == 2
    assert waiting["Model quote request"] == steps["Reserve belts"]["Model quote request"]
    initial_signal = waiting["Holon completion signal"]
    resumed_signal = steps["Replay the approval and wake the worker"]["Holon completion signal"]
    assert is_binary(initial_signal) and is_binary(resumed_signal)
    assert initial_signal != resumed_signal
    assert steps["Reject approval when the target cell is unavailable"]["Budget unchanged"]
    assert steps["Commit approval when the worker cannot start"]["Approval saved before wake"]
    assert steps["Replay the approval and wake the worker"]["Budget committed"]

    {final["Bearings cost"], final["Belts cost"], final["Balance"], final["Supplier requests"]}
  end
end
