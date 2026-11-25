defmodule Jido.Lab.Journeys.SupportOperations.AuthorizedChatTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.SupportOperations.AuthorizedChat, as: Scenario

  @tag :lab_verification
  test "an authorized model tool call links one issue across Chat replay" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Reject the other Telegram account"]["Provider issues"] == 0
    assert evidence["Reject the tool request for another case"]["Rejected tool case"] == "T-17"
    assert evidence["Reject the tool request for another case"]["Provider issues"] == 0

    first = evidence["Link the issue from the owner's Chat turn"]
    replay = evidence["Restart the agent and replay the Chat delivery"]

    assert first["Case"] == "T-28"
    assert first["Replay"] == false
    assert replay["Replay"] == true
    assert replay["Chat signal ID"] == first["Chat signal ID"]
    assert is_binary(first["Escalation tool call"])
    assert is_binary(replay["Escalation tool call"])
    assert replay["Linked issue"] == first["Linked issue"]
    assert replay["Provider issues"] == 1

    assert evidence["Reject another repository for the linked issue"]["Linked repository"] ==
             "lab/support"

    assert evidence["Return the existing issue"]["Provider issues"] == 1
    assert evidence["Return the existing issue"]["Case"] == "T-28"
  end
end
