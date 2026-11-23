defmodule Jido.Lab.ChatDelivery.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "normalizes the input message and rejects a conflicting delivery ID" do
    assert [
             %{"Message" => "Can you check the order?"},
             %{"Result" => "Chat rejected the delivery ID mismatch."}
           ] = run_default(Jido.Lab.ChatDelivery)
  end
end
