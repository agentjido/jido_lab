defmodule Jido.Lab.RiskReview.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "identifies the missing risk section and clears it after revision" do
    assert [
             %{"Missing section" => "Risk"},
             %{"Reviewer decision" => "revise"},
             %{"Missing section" => "None"}
           ] = run_default(Jido.Lab.RiskReview)
  end
end
