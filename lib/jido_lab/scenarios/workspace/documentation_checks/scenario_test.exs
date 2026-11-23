defmodule Jido.Lab.DocumentationChecksTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.DocumentationChecks

  @moduletag :lab_verification

  test "locates all planted missing files and accessibility labels" do
    assert [
             %{
               "Broken links" =>
                 "index.md:3 → setup.md\nguide/start.md:3 → api.md\nguide/start.md:4 → ../help.md"
             },
             %{"Missing labels" => "input#phone needs a label\nimg#trend needs alternative text"}
           ] = run_default(DocumentationChecks)
  end

  test "a field with an accessible name and a decorative image produce no findings" do
    assert {:ok, []} =
             DocumentationChecks.exercise_page("""
             <input type="tel" id="phone" aria-label="Telephone">
             <img id="trend" src="trend.png" alt="">
             """)
  end
end
