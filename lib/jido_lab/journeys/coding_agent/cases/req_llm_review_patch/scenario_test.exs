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

    assert evidence["Input signal"] == "realm.file.edit_revision"
    assert evidence["Verdict"] == "Rejected"
    assert evidence["Removed assertion"] =~ "=== false"
    assert evidence["Fixture files"] == "Unchanged"
    assert evidence["Write grant"] == "Denied"
    refute Process.alive?(session)
  end
end
