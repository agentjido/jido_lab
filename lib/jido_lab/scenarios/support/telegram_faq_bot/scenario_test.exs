defmodule Jido.Lab.TelegramFaqBotTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.TelegramFaqBot

  @moduletag :lab_verification

  test "the guided run shows one reply in the source chat" do
    assert [
             %{
               "Addressed FAQ input signal" => "jido.chat.message.received",
               "Addressed FAQ observed reply" => reply
             }
           ] = run_default(TelegramFaqBot)

    assert Jason.decode!(reply) == %{
             "chat_id" => "123",
             "text" => "The help desk opens at 09:00."
           }
  end

  test "the reply cites the original message and the agent handles only that message" do
    assert {:ok, %{reply: reply, answered: answered, addressed: id}} = TelegramFaqBot.exercise()
    assert %{"chat_id" => "123", "reply_parameters" => %{"message_id" => ^id}} = reply
    assert Map.values(answered) == [id]
  end
end
