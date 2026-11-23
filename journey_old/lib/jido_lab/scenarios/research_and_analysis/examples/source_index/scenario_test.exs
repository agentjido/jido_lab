defmodule Jido.Lab.SourceIndex.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "indexes both fixture modules with their source paths" do
    assert [
             %{"Paths" => "/listing.ex\n/project.ex"},
             _,
             %{"Module index" => "Listing /listing.ex\nProject /project.ex"}
           ] = run_default(Jido.Lab.SourceIndex)
  end
end
