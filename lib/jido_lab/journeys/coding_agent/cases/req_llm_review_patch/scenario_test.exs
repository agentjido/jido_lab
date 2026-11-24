defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMReviewPatchVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMReviewPatch, as: Scenario

  @tag :lab_verification
  test "reject a patch that weakens a test" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)

    assert %{status: :passed, state: nil, history: history} = Run.complete(run)
    evidence = history |> Enum.reverse() |> Enum.flat_map(&elem(&1, 1)) |> Map.new()

    steps = Map.new(history, fn {label, values} -> {label, Map.new(values)} end)

    assert steps["Deny a write to the reviewed file"]["Input signal"] ==
             "realm.file.edit_revision"

    caller = steps["Review the same diff in a caller-owned Session"]
    assert caller["Input signal"] == "jido.ai.request"
    assert caller["Agent Session unchanged"]
    assert is_binary(caller["Caller Session"])
    assert caller["Exported Thread revision"] > 1
    assert evidence["Verdict"] == "Rejected"
    assert evidence["Removed assertion"] =~ "=== false"
    assert evidence["Fixture files"] == "Unchanged"
    assert evidence["Write grant"] == "Denied"
    refute Process.alive?(session)
  end
end
