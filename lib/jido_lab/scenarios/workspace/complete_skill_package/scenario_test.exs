defmodule Jido.Lab.CompleteSkillPackage.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "reads the Jido package and refuses a path outside it" do
    assert [
             %{"Skill" => "jido"},
             %{"Excerpt" => excerpt},
             %{"Check" => "Path outside the skill package refused."}
           ] = run_default(Jido.Lab.CompleteSkillPackage)

    assert excerpt =~ "Internal Kata registry and routing"
  end
end
