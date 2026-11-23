defmodule Jido.Lab.WebChatHistoryTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.WebChatHistory

  @moduletag :lab_verification

  test "the default workbench run recovers the ordered transcript" do
    assert [
             %{
               "Before disconnect" => before,
               "After reconnect" => reconnected,
               "Second viewer message count" => "0",
               "Scripted model review" =>
                 "The reconnected surface includes all three messages in order."
             }
           ] = run_default(WebChatHistory)

    assert String.split(before, "\n", trim: true) == ["1: One"]
    assert String.split(reconnected, "\n", trim: true) == ["1: One", "2: Two", "3: Three"]
  end

  test "the history includes a missed message and deduplicates its repeat" do
    assert {:ok, %{sequences: [1, 2, 3], other_viewer: %{sequences: [], rendered: ""}}} =
             WebChatHistory.exercise()
  end
end
