defmodule Jido.Lab.Journeys.DocumentWork.RecoverAttachmentTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.DocumentWork.RecoverAttachment, as: Scenario

  @tag :lab_verification
  test "attachment replay after restart completes the saved file once" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    staged = evidence["Write the verified attachment to Realm"]
    replay = evidence["Replay completion with the same receipt"]
    assert staged["Completed imports"] == 0
    assert replay["Completed imports"] == 1
    assert replay["Files"] == 1
    assert replay["Downloads"] == 1
    assert replay["Original digest"] == staged["Original digest"]
  end
end
