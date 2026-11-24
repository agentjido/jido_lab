defmodule Jido.Lab.Journeys.WorkSystems.ResumePlaybookApprovalTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.WorkSystems.ResumePlaybookApproval, as: Scenario

  @tag :lab_verification
  test "the same approval releases the saved procedure once after restart" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)

    assert evidence["Restart the agent and reopen the Loom store"]["Restored run"] ==
             evidence["Replay the UI approval"]["Run"]

    assert evidence["Replay the request to open the approval"]["New events"] == 0
    assert evidence["Replay the UI approval"]["Completed approval steps"] == 1
  end
end
