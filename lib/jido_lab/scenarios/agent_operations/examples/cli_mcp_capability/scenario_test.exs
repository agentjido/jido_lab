defmodule Jido.Lab.CliMcpCapabilityTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.CliMcpCapability

  @moduletag :lab_verification

  @row %{"sku" => "P-17", "count" => 12}
  @error %{"status" => "error", "code" => "invalid_count", "field" => "count"}
  @success %{"status" => "ok", "record" => @row}

  test "the shell and MCP use the same validation and persist the same record" do
    assert {:ok, %{cli: cli, mcp: mcp}} = CliMcpCapability.exercise()

    assert cli == %{
             failure: %{content: @error, exit: 2},
             empty_after_error: [],
             success: %{content: @success, exit: 0},
             files: ["stock-count.json"],
             stored: @row
           }

    assert %{
             descriptor: %{
               "name" => "record_count",
               "inputSchema" => %{
                 "required" => ["sku", "count"],
                 "properties" => %{
                   "sku" => %{"type" => "string"},
                   "count" => %{"type" => "string"}
                 }
               }
             },
             failure: %{content: @error, is_error: true},
             empty_after_error: [],
             success: %{content: @success, is_error: false},
             files: ["stock-count.json"],
             stored: @row
           } = mcp
  end

  test "both interfaces reject a partial numeric input before writing" do
    assert {:ok, %{cli: cli, mcp: mcp}} = CliMcpCapability.exercise("12boxes")
    assert %{failure: %{content: @error, exit: 2}, empty_after_error: []} = cli
    assert %{failure: %{content: @error, is_error: true}, empty_after_error: []} = mcp
  end

  test "the workbench shows the comparison and empty output directories" do
    assert [
             %{
               "Stored count" => "P-17 · 12",
               "Typed error" => "invalid_count",
               "Files after invalid inputs" => "0 on both interfaces"
             }
           ] = run_default(CliMcpCapability)
  end
end
