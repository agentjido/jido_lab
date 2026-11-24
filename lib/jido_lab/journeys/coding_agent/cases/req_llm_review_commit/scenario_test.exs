defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMReviewCommitVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMReviewCommit, as: Scenario

  @tag :lab_verification
  test "GitHub Connect preserves the comment's commit and only current feedback changes the Realm" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    assert %{status: :passed, history: [applied, stale, invalid], state: nil} = Run.complete(run)

    assert {"Invalid commit", "Rejected"} in elem(invalid, 1)
    assert {"Realm writes", 0} in elem(stale, 1)
    assert {"Realm writes", 1} in elem(applied, 1)
    assert {"Comment commit", run.state.candidate.commit} in elem(applied, 1)
    refute File.exists?(run.state.git)
  end
end
