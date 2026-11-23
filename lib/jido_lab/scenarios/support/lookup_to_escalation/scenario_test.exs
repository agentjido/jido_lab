defmodule Jido.Lab.Journeys.Support.LookupToEscalationTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.Journeys.Support.LookupToEscalation

  @moduletag :lab_verification

  test "looks up and links an issue to the same case through the running journey agent" do
    assert [
             %{
               "Lookup signal" => "jido.chat.message.received",
               "Telegram reply" => "Printer replacement — Awaiting delivery",
               "Escalation signal" => "lab.case.eligible",
               "Stored issue ID" => "73"
             }
           ] = run_default(LookupToEscalation)
  end
end
