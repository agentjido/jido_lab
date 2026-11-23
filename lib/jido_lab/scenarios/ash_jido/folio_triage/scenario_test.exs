defmodule Jido.Lab.FolioTriage.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "assigns the original inbox item to the selected project" do
    assert [
             %{"Unassigned item" => item},
             %{"Assigned project" => "Catalog refresh"},
             %{"Project" => "Catalog refresh", "Project item" => item}
           ] = run_default(Jido.Lab.FolioTriage)
  end
end
