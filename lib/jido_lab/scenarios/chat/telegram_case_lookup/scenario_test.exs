defmodule Jido.Lab.TelegramCaseLookupTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.SignalStep
  alias Jido.Lab.TelegramCaseLookup

  @moduletag :lab_verification

  test "the owner sees the case and the second account sees a generic reply" do
    assert [
             %{
               "Owner input signal" => "jido.chat.message.received",
               "Other account input signal" => "jido.chat.message.received",
               "Owner observed reply" => owner,
               "Other account observed reply" => other
             }
           ] = run_default(TelegramCaseLookup)

    assert Jason.decode!(owner) == %{
             "chat_id" => "42",
             "text" => "Printer replacement — Awaiting delivery"
           }

    assert Jason.decode!(other) == %{
             "chat_id" => "84",
             "text" => "No case is available for this account."
           }
  end

  test "fails the exchange when the Telegram transport reply goes to an unexpected chat" do
    [{_label, %SignalStep{exchanges: [owner | _]} = step}] = TelegramCaseLookup.steps()
    owner = put_in(owner.reply["chat_id"], "84")
    expected = owner.reply
    observed = put_in(expected["chat_id"], "42")
    assert {:ok, fixture} = TelegramCaseLookup.setup(%{})

    try do
      assert {:error,
              {"Owner",
               {:unexpected_exchange, {"jido.chat.message.received", ^expected},
                {"jido.chat.message.received", ^observed}}}} =
               SignalStep.run(%{step | exchanges: [owner]}, fixture)
    after
      assert :ok = TelegramCaseLookup.close(fixture)
    end
  end
end
