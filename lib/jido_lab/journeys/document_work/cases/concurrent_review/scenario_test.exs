defmodule Jido.Lab.Journeys.DocumentWork.ConcurrentReviewTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.DocumentWork.ConcurrentReview, as: Scenario

  @tag :lab_verification
  test "the current provider and chat edits both reach one approved revision" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Submit approval for the old provider revision"]["Successful writes"] == 0
    assert evidence["Approve and write the reconciled draft"]["Published revision"] == "rev-3"
    assert evidence["Replay the provider change notice"]["Successful writes"] == 1
  end
end
