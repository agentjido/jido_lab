defmodule Jido.Lab.CliMcpCapability.Mcp do
  use Arbor.MCP.Server.Handler

  alias Jido.Lab.CliMcpCapability.Operation

  @tool "record_count"

  def tool, do: @tool

  @impl true
  def init(directory), do: {:ok, directory}

  @impl true
  def handle_list_tools(_cursor, directory) do
    descriptor = %{
      name: @tool,
      description: "Store the count for one fixture SKU.",
      inputSchema: %{
        "type" => "object",
        "properties" => %{"sku" => %{"type" => "string"}, "count" => %{"type" => "string"}},
        "required" => ["sku", "count"],
        "additionalProperties" => false
      }
    }

    {:ok, [descriptor], directory}
  end

  @impl true
  def handle_call_tool(@tool, %{"sku" => sku, "count" => count} = input, directory)
      when is_binary(sku) and is_binary(count) do
    result = Operation.run(directory, input)

    response = %{
      "content" => [%{"type" => "text", "text" => Jason.encode!(result)}],
      "structuredContent" => result,
      "isError" => result["status"] == "error"
    }

    {:ok, response, directory}
  end

  def handle_call_tool(_name, _input, directory),
    do: {:error, "Expected record_count with a string SKU and count", directory}
end
