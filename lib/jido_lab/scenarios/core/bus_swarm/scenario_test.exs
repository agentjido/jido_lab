defmodule Jido.Lab.BusSwarm.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "delivers the work signal to both subscribers" do
    assert [
             %{"Task" => "Check inventory"},
             %{"Subscriber receipts" => "Subscriber 1, Subscriber 2"}
           ] = run_default(Jido.Lab.BusSwarm)
  end
end
