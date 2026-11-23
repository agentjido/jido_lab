defmodule Jido.Lab.TurnMemoryRecovery.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "retains the committed reply until acknowledgement" do
    assert [
             %{"Saved reply" => "Unavailable with default submission"},
             %{
               "Committed revision" => "0 → 1",
               "Recovered reply" => "The upstream connection pool is at capacity.",
               "Before acknowledgement" => "Admission blocked while the result was retained",
               "After acknowledgement" =>
                 "Result cleared and admission reopened in a new activation"
             }
           ] = run_default(Jido.Lab.TurnMemoryRecovery)
  end
end
