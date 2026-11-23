# Compare stored records after an MCP tool schema change

A Jido agent discovers an MCP order tool through Connect. It records the
version 1 schema hash and commits a reviewed call. The fixture switches to
version 2 while a second reviewed version 1 plan is pending. Version 2
requires a currency.

## Expected result

Connect detects the schema change and rejects the pending plan before the
tool runs. The agent discovers version 2 and uses a fresh endpoint generation
to prepare and approve the new call. One record is stored on each version.
The agent reads both records and compares their reference, amount, and
currency. The negative test gives version 1 a different currency default and
checks that the comparison reports the difference.

The host-owned MCP client simulates two API versions. A scripted model reviews
the observed records. Run and test the same proof in the [Lab workbench](/workbench/connect-schema-drift).

```sh
mix test lib/jido_lab/scenarios/agent_operations/examples/connect_schema_drift
```
