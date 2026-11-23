defmodule Jido.Lab.ConnectCatalog do
  use Jido.Lab.Scenario, sources: ["../../agent.ex"]

  alias Jido.Lab.TurnMemory.IncidentAgent

  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "connect-catalog",
      primary_agent: %{
        module: IncidentAgent,
        file: "agent.ex",
        focus: ~s(route "lab.mcp.search_tools")
      },
      packages: ~w(jido jido_connect),
      summary: "Search the built-in MCP catalog and read a tool descriptor from local metadata.",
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

  defp search(state) do
    signal = IncidentAgent.search_signal!(%{id: state.id})

    with {:ok, %{ids: ids}} <- Runtime.with_agent(IncidentAgent, &Runtime.call(&1, signal)) do
      if state.id in ids do
        {:ok, state, [{"Input signal", signal.type}, {"Matching tools", Enum.join(ids, "\n")}]}
      else
        {:error, {:missing_tool, state.id}}
      end
    end
  end

  defp describe(state) do
    signal = IncidentAgent.describe_signal!(%{id: state.id})

    with {:ok, %{item: %{id: id} = item}} <-
           Runtime.with_agent(IncidentAgent, &Runtime.call(&1, signal)) do
      {:ok, state,
       [
         {"Input signal", signal.type},
         {"Tool ID", id},
         {"Descriptor", inspect(item, pretty: true)}
       ]}
    end
  end
end
