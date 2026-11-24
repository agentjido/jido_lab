defmodule Jido.Lab.Journeys.SupportOperations.AuthorizedChatTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.SupportOperations.AuthorizedChat, as: Scenario

  @tag :lab_verification
  test "an authorized Chat delivery produces one linked issue after replay" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Reject the other Telegram account"]["Provider issues"] == 0

    assert evidence["Reject another repository for the linked issue"]["Linked repository"] ==
             "lab/support"

    assert evidence["Return the existing issue"]["Provider issues"] == 1

    assert evidence["Return the existing issue"]["Case"] == "T-28"

    assert evidence["Return the existing issue"]["Case"] ==
             evidence["Admit the owner's escalation request"]["Authorized case"]
  end
end
