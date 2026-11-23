defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMIsolateTasksVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMIsolateTasks, as: Scenario

  @tag :lab_verification
  test "writes and closure stay in the Realm owned by each task" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    %{first: first, second: second} = run.state
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["Closed Realm"] == first.id
    assert evidence["Remaining Realm"] == second.id
    assert evidence["Remaining revision"] == evidence["Second task revision"]
    assert evidence["Remaining revision"] != evidence["First task revision"]
    refute Process.alive?(first.session)
    refute Process.alive?(second.session)
  end
end
