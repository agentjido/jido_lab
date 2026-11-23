defmodule Jido.Lab.MarketplaceDemand.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "stores the score after each adjustment" do
    assert [%{"Demand score" => "60"}, %{"Demand score" => "55"}, %{"Demand score" => "53"}] =
             run_default(Jido.Lab.MarketplaceDemand)
  end
end
