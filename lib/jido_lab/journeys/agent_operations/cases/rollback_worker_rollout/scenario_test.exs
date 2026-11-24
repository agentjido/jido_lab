defmodule Jido.Lab.Journeys.AgentOperations.RollbackWorkerRolloutTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.AgentOperations.RollbackWorkerRollout, as: Scenario

  @tag :lab_verification
  test "rolls back the same canary address and rejects its old completion" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    steps = Map.new(result.history, fn {label, evidence} -> {label, Map.new(evidence)} end)
    advanced = steps["Replace the canary with version 2"]
    restored = steps["Roll back the canary"]
    assert advanced["Worker address"] == restored["Worker address"]
    assert advanced["Activation"] != restored["Activation"]
    assert steps["Reject the old activation's completion"]["Job"] == "Pending"
    assert steps["Complete the job from the current activation"]["Job"] == "Completed"
  end
end
