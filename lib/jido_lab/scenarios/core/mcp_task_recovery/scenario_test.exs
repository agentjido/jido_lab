defmodule Jido.Lab.McpTaskRecoveryTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.McpTaskRecovery

  @moduletag :lab_verification
  @brief "Brief report: 3 open items."

  test "the replacement worker resumes the same MCP task after input" do
    assert {:ok,
            %{
              created: %{"taskId" => id, "status" => "working"},
              paused: %{
                "taskId" => id,
                "status" => "input_required",
                "inputRequests" => %{"format" => %{"method" => "elicitation/create"}}
              },
              finished: %{
                "taskId" => id,
                "status" => "completed",
                "result" => %{"content" => [%{"type" => "text", "text" => @brief}]}
              },
              old_worker: old,
              worker: replacement
            }} = McpTaskRecovery.exercise()

    assert is_binary(id)
    refute old == replacement
    refute Process.alive?(old)
  end

  test "the replacement returns a terminal task failure if the format is invalid" do
    assert {:ok,
            %{
              created: %{"taskId" => id},
              finished: %{
                "taskId" => id,
                "status" => "failed",
                "error" => %{"code" => -32602, "message" => "The format is unsupported."}
              }
            }} = McpTaskRecovery.exercise("unknown")
  end

  test "the workbench displays the retained task and report after replay" do
    assert [
             %{
               "MCP task ID" => id,
               "Before restart" => "Waiting for a report format",
               "After restart" => "Completed under the same task ID",
               "Report after replay" => @brief
             }
           ] = run_default(McpTaskRecovery)

    assert is_binary(id)
  end
end
