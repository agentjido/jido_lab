# Recover an MCP task after a worker restart

An ArborMCP client calls a report tool over BEAM-local MCP transport. The
server's task store assigns an ID. A Jido worker asks the reader to select
a report format, then stops. A replacement Jido worker starts with the same
agent ID and uses the MCP task store to continue the report.

## Expected result

The client sees the same task ID waiting for input before and after the worker
stops. A response to an unknown request leaves the task waiting. The replacement
worker uses the accepted response to complete the same task. Repeating the
response and the resume signal returns the original report.

The fixture uses the MCP Tasks extension and an in-memory store. It checks
recovery across a Jido worker restart while the MCP server and store run.
A scripted model reviews the recorded task ID and result. The default run
uses local fixtures and synthetic report data.

## Run it

Use the [Lab workbench](/workbench/mcp-task-recovery) or run the test suite:

```sh
mix test lib/jido_lab/scenarios/agent_operations/examples/mcp_task_recovery
```

[MCP Tasks extension](https://tasks.extensions.modelcontextprotocol.io/specification/2026-07-28/tasks).
