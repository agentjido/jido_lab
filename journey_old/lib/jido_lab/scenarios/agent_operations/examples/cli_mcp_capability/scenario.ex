defmodule Jido.Lab.CliMcpCapability do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../stock_count.ex"]

  alias Jido.Lab.TurnMemory.IncidentAgent

  alias Arbor.MCP.Client
  alias Arbor.MCP.Server
  alias Jido.Lab.ScriptedReview
  alias __MODULE__.{Mcp, Operation}

  @command Path.join(__DIR__, "cli.exs")
  @sku "P-17"
  @count "12"
  @invalid "-2"

  @impl true
  def definition do
    %{
      id: "cli-mcp-capability",
      primary_agent: %{
        module: IncidentAgent,
        file: "agent.ex",
        focus: ~s(route "lab.stock.record")
      },
      summary:
        "Call one Jido operation from a shell command and an MCP tool. Compare results and errors.",
      packages: ~w(jido arbor_mcp),
      fixture:
        "Separate temporary output directories, local CLI and MCP, and scripted model review",
      source_url: "https://github.com/joelhooks/rat-stack"
    }
  end

  @impl true
  def steps, do: [{"Compare the CLI and MCP output for two inputs", &prove/1}]

  def exercise(invalid \\ @invalid) do
    root = Path.join(System.tmp_dir!(), "lab-stock-count-#{Jido.Id.uuid7()}")
    cli = Path.join(root, "cli")
    mcp = Path.join(root, "mcp")

    try do
      File.mkdir_p!(cli)
      File.mkdir_p!(mcp)

      with {:ok, from_cli} <- compare(cli, &invoke_cli(cli, &1), invalid),
           {:ok, from_mcp} <- via_mcp(mcp, invalid) do
        {:ok, %{cli: from_cli, mcp: from_mcp}}
      end
    after
      File.rm_rf(root)
    end
  end

  defp compare(directory, invoke, invalid) do
    with {:ok, failure} <- invoke.(invalid),
         {:ok, empty} <- File.ls(directory),
         {:ok, success} <- invoke.(@count),
         {:ok, files} <- File.ls(directory),
         {:ok, content} <- File.read(Path.join(directory, Operation.filename())),
         {:ok, stored} <- Jason.decode(content) do
      {:ok,
       %{
         failure: failure,
         empty_after_error: empty,
         success: success,
         files: files,
         stored: stored
       }}
    end
  end

  defp invoke_cli(directory, count) do
    {output, code} =
      System.cmd(
        "mix",
        [
          "run",
          "--no-start",
          "--no-compile",
          "--no-deps-check",
          @command,
          "record-count",
          @sku,
          count
        ],
        env: [
          {"LAB_STOCK_DIR", directory},
          {"MIX_ENV", Atom.to_string(Mix.env())},
          {"MIX_OS_CONCURRENCY_LOCK", "0"}
        ]
      )

    with {:ok, content} <- Jason.decode(output), do: {:ok, %{content: content, exit: code}}
  end

  defp via_mcp(directory, invalid) do
    with {:ok, server} <-
           Server.start_link(handler: Mcp, handler_args: directory, transport: :beam) do
      try do
        case Client.with_connection({:beam, server: server}, &compare_mcp(&1, directory, invalid)) do
          {:ok, result} -> result
          {:error, _reason} = error -> error
        end
      after
        Server.stop(server)
      end
    end
  end

  defp compare_mcp(client, directory, invalid) do
    name = Mcp.tool()

    with {:ok, %{"tools" => [%{"name" => ^name} = descriptor]}} <-
           Client.list_tools(client, format: :map),
         {:ok, comparison} <- compare(directory, &invoke_mcp(client, &1), invalid) do
      {:ok, Map.put(comparison, :descriptor, descriptor)}
    else
      {:error, _reason} = error -> error
      other -> {:error, {:unexpected_tool_list, other}}
    end
  end

  defp invoke_mcp(client, count) do
    with {:ok, %{"structuredContent" => content} = result} <-
           Client.call_tool(client, Mcp.tool(), %{"sku" => @sku, "count" => count}, format: :map) do
      {:ok, %{content: content, is_error: Map.get(result, "isError", false)}}
    end
  end

  defp prove(state) do
    with {:ok,
          %{
            cli: %{
              failure: %{content: %{"code" => code} = failure, exit: 2},
              empty_after_error: [],
              success: %{content: %{"record" => row} = success, exit: 0},
              stored: row
            },
            mcp: %{
              descriptor: %{"name" => name},
              failure: %{content: failure, is_error: true},
              empty_after_error: [],
              success: %{content: success, is_error: false},
              stored: row
            }
          } = evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check matching rows, typed errors, shell exit codes, and both empty output directories.",
             evidence,
             "The interfaces returned the same count and error. Each stored one file after valid input."
           ) do
      {:ok, state,
       [
         {"Stored count", "#{row["sku"]} · #{row["count"]}"},
         {"Discovered MCP tool", name},
         {"Typed error", code},
         {"CLI exit codes", "2 for invalid input, 0 for valid input"},
         {"MCP error flag", "True for invalid input"},
         {"Files after invalid inputs", "0 on both interfaces"},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_capability_evidence, other}}
    end
  end
end
