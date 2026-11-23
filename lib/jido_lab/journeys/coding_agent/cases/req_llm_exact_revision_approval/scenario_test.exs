defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMExactRevisionApprovalVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMExactRevisionApproval, as: Scenario

  @tag :lab_verification
  test "only current approval changes the file and replay returns the previous decision" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["Old approval"] == "Rejected"
    assert evidence["Host edit"] == "Preserved"
    assert evidence["Duplicate approval"] == "Ignored"
    assert evidence["Final revision"] == evidence["Approved revision"]
    assert evidence["Final revision"] != evidence["Host revision"]
    refute Process.alive?(session)
  end
end
