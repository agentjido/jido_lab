# Validate Alice’s replacement state

Use the Jarvis proposal parser to accept or reject a scripted model reply.

Jarvis uses a bounded replacement state on each Alice pulse. Run this example with
a complete reply and with a missing focus field. The full Jarvis app also includes
Chat, SQLite memory, timers, and a VSM review workflow.

## Expected result

The default run accepts a complete replacement and waits.

## Run and verify

Open this example in the Lab workbench at `/workbench/jarvis-proposal`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/agent_operations/examples/jarvis_proposal
```
