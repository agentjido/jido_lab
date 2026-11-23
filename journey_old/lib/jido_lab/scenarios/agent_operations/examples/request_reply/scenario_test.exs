defmodule Jido.Lab.RequestReply.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "correlates the reply with the original request" do
    assert [
             %{"Request ID" => request},
             %{"Reply signal" => "lab.round_trip.reply"},
             %{"Reply request ID" => request, "Check" => "ID and message match."}
           ] = run_default(Jido.Lab.RequestReply)
  end
end
