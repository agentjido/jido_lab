defmodule Jido.Lab.JarvisProposal.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "accepts a complete replacement and waits" do
    assert [_, %{"Decision" => "Proposal accepted", "Next wake" => "Wait"}] =
             run_default(Jido.Lab.JarvisProposal)
  end
end
