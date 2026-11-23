defmodule Jido.Lab.IndependentPatchAcceptanceTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.IndependentPatchAcceptance

  @moduletag :lab_verification

  test "fixed tests reject a weakened assertion and accept the fix by exact commit" do
    assert [
             %{
               "Weak commit" => weak,
               "Corrected commit" => correct,
               "Saved verdicts" => rendered,
               "Scripted model review" =>
                 "The fixed acceptance suite rejected the weakened test and accepted the formatter fix."
             }
           ] = run_default(IndependentPatchAcceptance)

    assert weak =~ ~r/\A[0-9a-f]{40}\z/
    assert correct =~ ~r/\A[0-9a-f]{40}\z/
    refute weak == correct

    assert String.split(rendered, "\n", trim: true) == [
             "#{weak}: Rejected",
             "#{correct}: Accepted"
           ]
  end
end
