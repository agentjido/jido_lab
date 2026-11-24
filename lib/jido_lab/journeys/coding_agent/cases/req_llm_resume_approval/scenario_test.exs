defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMResumeApprovalVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMResumeApproval, as: Scenario

  @tag :lab_verification
  test "a new agent process restores a pending patch and applies one approval" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    %{agent: original, checkpoint_root: checkpoint_root} = run.state

    assert %{status: :running, next: 2, state: %{agent: restored}} =
             run = run |> Run.step() |> Run.step()

    refute original == restored
    refute Process.alive?(original)
    assert Process.alive?(restored)
    assert File.dir?(checkpoint_root)
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["Restored patch"] == evidence["Approved patch"]
    assert evidence["Stale writer revision"] == 1
    assert evidence["Rejected proposed checkpoint"] == 3
    assert evidence["Retained checkpoint"] == 2
    assert evidence["Duplicate approval"] == "Ignored"
    assert evidence["Stored decisions"] == 1
    assert evidence["Final revision"] == evidence["Applied revision"]
    refute Process.alive?(restored)
    refute File.exists?(checkpoint_root)
  end
end
