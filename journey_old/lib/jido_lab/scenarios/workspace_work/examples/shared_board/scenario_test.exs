defmodule Jido.Lab.SharedBoard.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "reads the observation in a second worker and writes its review" do
    assert [
             %{"Observer posted" => observation},
             %{"Reviewer read" => observation},
             %{
               "observer.txt" => observation,
               "reviewer.txt" => "Reviewed: Two listings need photos"
             }
           ] = run_default(Jido.Lab.SharedBoard)
  end
end
