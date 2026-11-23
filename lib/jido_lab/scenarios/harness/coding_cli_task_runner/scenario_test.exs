defmodule Jido.Lab.CodingCliTaskRunnerTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Harness.Event
  alias Jido.Lab.CodingCliTaskRunner

  @moduletag :lab_verification

  test "the fixture workflow shows the file change and cancellation" do
    assert [
             %{
               "Completed run" => "Updating README.md\nChanged README.md",
               "Changed file" => "# Project\n\nSetup instructions added.\n",
               "Cancelled run" => "cancelled",
               "Provider process" => "stopped"
             },
             %{
               "Realm README" => "# Project\n\nSetup instructions added.\n",
               "Scripted model review" => "The returned patch matches the reviewed README."
             }
           ] = run_default(CodingCliTaskRunner)
  end

  test "replay retains progress and cancellation emits one terminal event" do
    assert {:ok, %{completed: completed, cancelled: cancelled}} = CodingCliTaskRunner.exercise()
    assert completed.result.status == :completed
    assert Enum.any?(completed.events, &(&1.type == :output_text_delta))
    assert List.last(completed.events).type == :run_completed

    assert cancelled.process_stopped
    assert cancelled.contents == "# Project\n"
    assert cancelled.progress.type == :output_text_delta

    assert [%Event{type: :run_cancelled}] =
             Enum.filter(cancelled.result.events, &Event.terminal?/1)
  end

  test "the returned patch matches the Realm checkout and preserves its sibling" do
    assert {:ok, evidence} = CodingCliTaskRunner.exercise_patch()

    assert evidence.patch ==
             "--- a/README.md\n+++ b/README.md\n@@ -1 +1,3 @@\n # Project\n+\n+Setup instructions added.\n"

    assert evidence.original == "# Project\n"
    assert evidence.revised == "# Project\n\nSetup instructions added.\n"
    assert evidence.sibling_digest == Base.encode16(:crypto.hash(:sha256, evidence.original))
  end
end
