defmodule Jido.Lab.SupportChat.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "reads an unused fixture ticket and its agent and queue state" do
    assert [
             %{"Ticket status" => "Open", "Saved exchanges" => "0"},
             %{"Agent ID" => "northstar", "Residency" => "Offline"},
             %{"Waiting for human support" => "None"}
           ] = run_default(Jido.Lab.SupportChat)
  end
end
