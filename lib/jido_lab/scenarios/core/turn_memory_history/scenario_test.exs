defmodule Jido.Lab.TurnMemoryHistory.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "replays the same messages and tool calls with a smaller history" do
    assert [
             %{"Committed prior turns" => "2"},
             %{"Model messages" => "22 in each history, with identical content"},
             %{
               "Turn status" => "Both replays committed",
               "Tool calls" => "7 in each replay",
               "History reduction" => reduction
             }
           ] = run_default(Jido.Lab.TurnMemoryHistory)

    assert {bytes, " JSON bytes"} = Integer.parse(reduction)
    assert bytes > 0
  end
end
