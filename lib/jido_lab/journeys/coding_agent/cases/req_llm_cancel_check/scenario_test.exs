defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMCancelCheckVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMCancelCheck, as: Scenario

  @tag :lab_verification
  test "cancellation stops the Shell worker and a late result leaves the report absent" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    assert %{status: :passed, history: history, state: nil} = Run.complete(run)

    values = Enum.flat_map(history, &elem(&1, 1))
    assert {"Shell worker", "Running"} in values
    assert {"Other session result", "Rejected"} in values
    assert {"Early result", "Rejected"} in values
    assert {"Shell worker", "Stopped"} in values
    assert {"Cancelled check", run.state.check_id} in values
    assert {"Late success", "Ignored"} in values
    assert {"Check report", "Absent"} in values
    assert {"Claimed success", "Rejected"} in values
    assert {"Fresh check", "Passed"} in values
    refute {"Report check ID", run.state.check_id} in values
    refute Process.alive?(run.state.agent)
  end
end
