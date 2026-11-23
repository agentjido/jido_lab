defmodule Jido.Lab.ReadOnly.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "denies a write and leaves the file tree empty" do
    assert [
             %{"Files" => "Empty"},
             %{"Result" => "Policy denied execution."},
             %{"Files" => "Empty"}
           ] = run_default(Jido.Lab.ReadOnly)
  end
end
