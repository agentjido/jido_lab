defmodule JidoLab.Scenarios.ConnectCatalog do
  use JidoLab.Scenario

  alias Jido.Connect.{Catalog, MCP}

  @impl true
  def definition do
    %{
      id: "connect-catalog",
      packages: ~w(jido_connect),
      chapter: "Connect",
      group: "Tool discovery",
      title: "Discover and inspect a Connect tool",
      description:
        "Search the built-in MCP catalog and read a tool descriptor from local metadata.",
      fields: [
        %{
          id: "tool",
          label: "MCP tool",
          default: "mcp.tools.list",
          choices: ["mcp.tools.list", "mcp.tool.call"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"tool" => id}), do: {:ok, %{id: id}}

  @impl true
  def steps,
    do: [{"Search the MCP catalog", &search/1}, {"Read the tool descriptor", &describe/1}]

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp search(state) do
    case Catalog.search_items(state.id, modules: [MCP]) do
      results when is_list(results) ->
        ids = Enum.map(results, & &1.item.id)

        if state.id in ids,
          do: {:ok, state, [{"Matching tools", Enum.join(ids, "\n")}]},
          else: {:error, {:missing_tool, state.id}}

      {:error, _} = error ->
        error
    end
  end

  defp describe(state) do
    with {:ok, %{id: id} = item} <- Catalog.describe_item(state.id, modules: [MCP]) do
      {:ok, state, [{"Tool ID", id}, {"Descriptor", inspect(item, pretty: true)}]}
    end
  end
end
