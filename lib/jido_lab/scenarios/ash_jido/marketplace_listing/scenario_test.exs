defmodule Jido.Lab.MarketplaceListing.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "stores the proposed price through the generated action" do
    assert [
             %{"Stored price in cents" => "1000"},
             %{"Before (cents)" => "1000", "After (cents)" => "2500"},
             %{"Stored price in cents" => "2500"}
           ] = run_default(Jido.Lab.MarketplaceListing)
  end
end
