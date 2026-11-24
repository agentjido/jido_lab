defmodule Jido.Lab.Journeys.SoftwareDelivery.LostPublicationReplyTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.SoftwareDelivery.LostPublicationReply, as: Scenario

  @tag :lab_verification
  test "recovers the existing draft after a lost reply" do
    evidence = verify("after-create")
    assert evidence["Draft disposition"] == "reconciled"
    assert evidence["Create requests"] == 1
  end

  @tag :lab_verification
  test "creates the draft after the first request failed before the effect" do
    evidence = verify("before-create")
    assert evidence["Draft disposition"] == "created"
    assert evidence["Create requests"] == 2
  end

  defp verify(failure) do
    assert {:ok, run} =
             Run.start(Map.put(Scenario.definition(), :module, Scenario), %{"failure" => failure})

    completed = Run.complete(run)
    assert completed.status == :passed, inspect(completed.history, limit: :infinity)
    assert completed.state == nil
    steps = Map.new(completed.history, fn {label, evidence} -> {label, Map.new(evidence)} end)

    intake = steps["Admit the issue from Telegram"]
    prepared = steps["Prepare and check the candidate"]
    recovery = steps["Recover and publish the checked draft"]
    replay = steps["Replay publication"]

    assert intake["Job ID"] == recovery["Job ID"]
    assert intake["Loom run"] == recovery["Loom run"]
    assert prepared["Candidate commit"] == recovery["Draft head commit"]
    assert recovery["Draft number"] == replay["Draft number"]
    assert replay["Draft count"] == 1
    assert replay["Chat replies"] == 1

    recovery
  end
end
