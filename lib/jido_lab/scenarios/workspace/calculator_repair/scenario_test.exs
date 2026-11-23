defmodule Jido.Lab.CalculatorRepair.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "reads the repaired implementation through Jido Shell" do
    assert [
             %{"Original source" => original},
             _,
             %{"Jido Shell command" => "cat /lib/calculator.ex", "Output" => repaired}
           ] = run_default(Jido.Lab.CalculatorRepair)

    assert original =~ "left - right"
    assert repaired =~ "left + right"
  end
end
