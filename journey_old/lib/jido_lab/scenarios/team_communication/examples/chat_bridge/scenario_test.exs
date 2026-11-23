defmodule Jido.Lab.ChatBridge.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "routes both ways and suppresses a repeated delivery" do
    assert [
             %{"Agent reply" => "Received from Discord: The bridge is ready."},
             %{
               "Agent reply" => "Received from Telegram: The bridge is ready.",
               "Delivery ID" => delivery
             },
             %{"Delivery ID" => delivery, "New messages" => "0"}
           ] = run_default(Jido.Lab.ChatBridge)
  end
end
