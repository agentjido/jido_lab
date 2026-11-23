defmodule Jido.Lab.WorkSystemReview.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "requests a revision after review and accepts the corrected note" do
    assert [
             %{"Review" => "Failed. The risk section is missing."},
             %{"Owner decision" => "request_revision"},
             %{"Outcome" => "Revised note passed and was accepted."}
           ] = run_default(Jido.Lab.WorkSystemReview)
  end
end
