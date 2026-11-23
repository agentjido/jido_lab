defmodule Jido.Lab.EveTemplates.EveCodingAgentTemplateTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EveTemplates.EveCodingAgentTemplate

  @moduletag :lab_verification

  test "the Slack session shows a real patch and test for one commit" do
    assert {:ok, evidence} = EveCodingAgentTemplate.exercise()
    assert evidence.thread == "1700000000.000001"
    assert evidence.branch == "lab/issue-44"
    assert evidence.commit != evidence.base
    assert evidence.diff =~ "+Setup instructions added."
    assert evidence.tests == "Setup instructions present"
    assert evidence.view =~ "Branch: lab/issue-44"
    assert evidence.view =~ "Base commit: #{evidence.base}"
    assert evidence.view =~ "Diff commit: #{evidence.commit}"
    assert evidence.view =~ "Test commit: #{evidence.commit}"
    assert evidence.view =~ "Test result: Setup instructions present"
  end
end
