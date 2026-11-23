defmodule Jido.Lab.FailedTurn.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "fails the turn and preserves the committed state" do
    assert [
             %{"Turn status" => "Failed"},
             %{"Check" => "The agent state and revision stayed the same."}
           ] = run_default(Jido.Lab.FailedTurn)
  end
end
