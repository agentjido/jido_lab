defmodule Jido.Lab.Journeys.ContentPublishing.RetractStagedReleaseTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.ContentPublishing.RetractStagedRelease, as: Scenario

  @tag :lab_verification
  test "a lost deletion reply recovers one deletion and prevents the second announcement" do
    assert verify("revoke") == {1, 0, 1}
  end

  @tag :lab_verification
  test "a valid source reaches both destinations once" do
    assert verify("retain") == {1, 1, 0}
  end

  defp verify(mode) do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"source" => mode})
    completed = Run.complete(run)
    assert completed.status == :passed, inspect(completed.history, limit: :infinity)
    assert completed.state == nil
    steps = Map.new(completed.history, fn {label, evidence} -> {label, Map.new(evidence)} end)

    staged = steps["Stage the release manifest"]
    final = steps["Recover and verify the publication"]
    assert staged["Manifest digest"] == final["Manifest digest"]
    assert staged["Loom run"] == final["Loom run"]

    {final["First announcements"], final["Second announcements"], final["Messages deleted"]}
  end
end
