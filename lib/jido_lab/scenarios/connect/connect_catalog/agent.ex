defmodule Jido.Lab.ConnectCatalog.Agent do
  use Jido.Agent, name: "lab_mcp_catalog_reader"

  alias Jido.Connect.{Catalog, MCP}

  routes do
    signal_source("/lab/connect-catalog")

    route "lab.mcp.search_tools", as: :search do
      action %{id: id}, schema: Jido.Joi.object(%{id: Jido.Joi.string()}) do
        case Catalog.search_items(id, modules: [MCP]) do
          results when is_list(results) -> {:ok, %{ids: Enum.map(results, & &1.item.id)}}
          {:error, _reason} = error -> error
        end
      end

      state(:unchanged)
      reply("lab.mcp.tools_found", from: output())
    end

    route "lab.mcp.describe_tool", as: :describe do
      action %{id: id}, schema: Jido.Joi.object(%{id: Jido.Joi.string()}) do
        with {:ok, item} <- Catalog.describe_item(id, modules: [MCP]), do: {:ok, %{item: item}}
      end

      state(:unchanged)
      reply("lab.mcp.tool_described", from: output())
    end
  end
end
