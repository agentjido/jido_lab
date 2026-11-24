defmodule Jido.Lab.Journeys.SoftwareDelivery.RecoverSavedJobTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.SoftwareDelivery.RecoverSavedJob, as: Scenario

  @tag :lab_verification
  test "the saved Harness result can publish only its checked commit" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Reject the changed proposal"]["Provider writes"] == 0
    checked = evidence["Accept the saved change and verify its commit"]["Checked commit"]
    assert evidence["Replay the publication request"]["Published commit"] == checked
    assert evidence["Replay the publication request"]["Provider writes"] == 1
  end
end
