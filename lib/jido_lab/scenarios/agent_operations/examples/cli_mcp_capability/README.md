# Record a stock count through CLI and MCP

The shell command and MCP tool send their inputs to the same Jido agent.
Both accept a fixture SKU and a count from 0 through 10,000. The agent
checks the input before it writes the count. The Lab starts a shell
process and uses ArborMCP over local BEAM transport. Each interface has
its own temporary output directory.

## Expected result

Both interfaces return the same typed `invalid_count` error for a
negative count. The CLI exits with status 2 and the MCP result sets
`isError`. Both directories are empty after the rejected input.
For valid input, both interfaces return and save the same SKU and
numeric count. A scripted model reviews the run evidence.

## Run and verify

Open `/workbench/cli-mcp-capability` and run the example. Select
**Verify**, then **Verify example** for the ExUnit checks.

```sh
LAB_STOCK_DIR="$(mktemp -d)" mix run --no-start \
  lib/jido_lab/scenarios/agent_operations/examples/cli_mcp_capability/cli.exs record-count P-17 12
mix test lib/jido_lab/scenarios/agent_operations/examples/cli_mcp_capability
```

[Rat Stack capability example](https://github.com/joelhooks/rat-stack)
