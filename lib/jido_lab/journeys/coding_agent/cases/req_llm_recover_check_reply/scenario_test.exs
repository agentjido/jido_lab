defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMRecoverCheckReplyVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMRecoverCheckReply, as: Scenario

  @tag :lab_verification
  test "a lost reply is recovered by ID without running the named check again" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    %{session: session, request_id: id} = run.state
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["First reply"] == "Dropped"
    assert evidence["Caller handle released"]
    assert evidence["Agent activation replaced"]
    assert evidence["Recovered run"] == id
    assert evidence["Check runs"] == "1"
    assert evidence["Changed request"] == "Rejected"
    refute Process.alive?(session)
  end
end
