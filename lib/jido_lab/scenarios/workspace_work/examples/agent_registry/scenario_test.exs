defmodule Jido.Lab.AgentRegistryTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.AgentRegistry

  @moduletag :lab_verification

  @guide "The approved weekly report runs on Friday."
  @paths ["/agent-guide.txt", "/agent-instructions.txt", "/agent-manifest.json"]

  test "both independent installs match the manifest and deny the draft writer" do
    assert {:ok, [first, second]} = AgentRegistry.exercise()
    assert first.sandbox != second.sandbox

    manifest = __DIR__ |> Path.join("agent-manifest.json") |> File.read!() |> Jason.decode!()
    expected = manifest["files"]

    for install <- [first, second] do
      assert %{
               status: :installed,
               version: 1,
               files: ^expected,
               tools: ["read_agent_guide"],
               paths: @paths,
               guide: @guide
             } = install

      assert install.denied == "model requested a tool that is not allowed"
    end
  end

  test "a checksum mismatch leaves both sandboxes empty" do
    assert {:ok, [first, second]} = AgentRegistry.exercise(:modified)

    assert first == second

    assert first == %{
             status: :rejected,
             error: {:checksum_mismatch, "/agent-guide.txt"},
             paths: []
           }
  end

  test "the workbench displays both installs and the scoped result" do
    assert [
             %{
               "Installed manifest" => "weekly-report v1 in 2 sandboxes",
               "Allowed tool" => "read_agent_guide",
               "Blocked tool" => "write_draft",
               "Scripted agent answer" => @guide
             }
           ] = run_default(AgentRegistry)
  end
end
