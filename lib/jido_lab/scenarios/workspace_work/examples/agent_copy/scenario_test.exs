defmodule Jido.Lab.AgentCopy.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "copies the original bytes to the report" do
    assert [%{"Output" => original}, %{"Signal" => "lab.report.copy"}, %{"Report" => original}] =
             run_default(Jido.Lab.AgentCopy)

    assert original == "The lab report is ready."
  end
end
