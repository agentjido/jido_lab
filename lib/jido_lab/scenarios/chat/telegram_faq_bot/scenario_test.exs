defmodule Jido.Lab.TelegramFaqBotTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.TelegramFaqBot

  @moduletag :lab_verification

  test "the guided run shows one reply in the source chat" do
    assert [
             %{
               "Chat" => "123",
               "Reply" => "The help desk opens at 09:00.",
               "Handled messages" => "1"
             }
           ] = run_default(TelegramFaqBot)
  end

  test "the reply cites the original message and the agent handles only that message" do
    assert {:ok, %{reply: reply, answered: answered, addressed: id}} = TelegramFaqBot.exercise()
    assert %{"chat_id" => "123", "reply_parameters" => %{"message_id" => ^id}} = reply
    assert Map.values(answered) == [id]
  end
end
