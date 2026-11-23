defmodule Jido.Lab.Section9RolePolicy.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "permits the evaluator to evaluate a candidate" do
    assert [
             %{"Proposed action" => "evaluate_candidate"},
             %{"Decision" => "Evaluator proposal accepted."}
           ] = run_default(Jido.Lab.Section9RolePolicy)
  end
end
