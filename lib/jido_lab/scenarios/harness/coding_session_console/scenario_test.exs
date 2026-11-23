defmodule Jido.Lab.CodingSessionConsoleTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.CodingSessionConsole

  @moduletag :lab_verification

  test "the reconnected console shows output, progress, and the approval request in order" do
    assert [
             %{
               "Reconnected console" => console,
               "Provider result" => "Ready to write notes.txt.Permission denied.",
               "Protected file" => "absent"
             }
           ] = run_default(CodingSessionConsole)

    assert String.split(console, "\n", trim: true) == [
             "Text: Ready to write notes.txt.",
             "Progress: Write notes.txt (pending)",
             "Permission: Write notes.txt",
             "[Deny write]"
           ]
  end

  test "the denied request reaches ACP and leaves the file absent" do
    assert {:ok, %{decision: "reject-once", protected_file: "absent"}} =
             CodingSessionConsole.exercise()
  end
end
