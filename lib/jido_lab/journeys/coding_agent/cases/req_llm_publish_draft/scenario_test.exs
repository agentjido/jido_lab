defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMPublishDraftVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMPublishDraft, as: Scenario

  @tag :lab_verification
  test "one GitHub draft names the verified commit and publication replay makes no request" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    values = Enum.flat_map(history, &elem(&1, 1))
    assert {"Connector create calls", 0} in values
    assert {"Connector create calls", 1} in values
    assert {"Draft head commit", run.state.commit} in values
    assert {"Publication", "Returned original draft"} in values
    refute File.exists?(run.state.git.root)
  end
end
