defmodule Jido.Lab.Journeys.AgentOperations.RotateConnectorLeaseTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.AgentOperations.RotateConnectorLease, as: Scenario

  @tag :lab_verification
  test "an expired lease cannot start a call and delayed callbacks stay within their tenant" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Reject a new call with the expired lease"]["Provider requests"] == 2
    assert evidence["Reject a callback from the other tenant"]["Completed jobs"] == 0
    assert evidence["Replay the held callback"]["Completed jobs"] == 1
    assert evidence["Complete the other tenant's own job"]["Completed jobs"] == 2
  end
end
