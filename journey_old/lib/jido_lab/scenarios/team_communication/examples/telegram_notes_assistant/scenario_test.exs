defmodule Jido.Lab.TelegramNotesAssistantTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.TelegramNotesAssistant

  @moduletag :lab_verification

  test "the default run restores the note for the original chat" do
    assert [
             %{
               "Original chat" => "Schedule the printer service on Friday.",
               "Other chat" => "No note in this chat."
             }
           ] = run_default(TelegramNotesAssistant)
  end

  test "the other chat receives no file content and the saved note remains on disk" do
    assert {:ok, %{owner: owner, other: other, stored_note: note}} =
             TelegramNotesAssistant.exercise()

    assert %{"chat_id" => "42", "text" => "Schedule the printer service on Friday."} = owner

    assert %{"chat_id" => "84", "text" => "No note in this chat."} = other
    assert owner["text"] == note
  end
end
