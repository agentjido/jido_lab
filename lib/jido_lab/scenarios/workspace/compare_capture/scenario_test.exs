defmodule Jido.Lab.CompareCapture.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "preserves the captured bytes after the live file changes" do
    assert [
             %{"Captured input" => "Original report"},
             %{"Live input" => "Revised report"},
             %{"Captured input" => "Original report", "Live input" => "Revised report"}
           ] = run_default(Jido.Lab.CompareCapture)
  end
end
