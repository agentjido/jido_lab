defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMMultiFileConflictVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMMultiFileConflict, as: Scenario

  @tag :lab_verification
  test "a conflict restores the first write and a fresh patch preserves the host edit" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["Malformed patch"] == "Rejected before edits"
    assert evidence["Conflict"] == "lib/req_llm.ex"
    assert evidence["Restored file"] == "lib/req_llm/options.ex"
    assert evidence["Host edit"] == "Preserved"
    assert evidence["Files changed"] == 2
    assert evidence["Other files"] == "Unchanged"
    refute Process.alive?(session)
  end
end
