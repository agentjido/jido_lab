defmodule Jido.Lab.Journeys.SupportOperations.TransferCaseTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.SupportOperations.TransferCase, as: Scenario

  @tag :lab_verification
  test "current ownership controls access and the issue links the current evidence" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Reject the original owner's UI approval"]["Provider issues"] == 0
    assert evidence["Replay the original Chat delivery"]["Provider issues"] == 0
    assert evidence["Try the same external sender ID from another tenant"]["Case fields"] == 0
    assert evidence["Reject a cross-tenant attachment request"]["Attachment bytes"] == 0
    assert evidence["Replay the current approval"]["Provider issues"] == 1
  end
end
