# Rotate a connector lease

Two tenants start jobs against the same GitHub record ID. Each has its own
Ash job, operation identifier, and waiting Loom run. Hold the completion
signals. Load the west lease with an expired fixture timestamp. A new call
under that lease produces no HTTP request. A typed Jidoka UI action requests
renewal. A scripted tool call for the other tenant stops before credential
resolution. The accepted tool call uses the renewed lease from the trusted
resolver for the original tenant and operation.

Deliver the west callback with the east identity. Both runs stay waiting.
Deliver the original west callback with its verified identity and replay it.
West has one receipt. East completes only when its own callback arrives.

The transport records fixture requests outside the agent. For live use, the
host must provide a Connect credential resolver and verify webhook identity
before it supplies the callback tenant. Store the operation ID with the
provider request so the return path can correlate the response.

```sh
mix test lib/jido_lab/journeys/agent_operations/cases/rotate_connector_lease
```
