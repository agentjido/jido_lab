# Compare full and filtered turn history

Measure two caller-owned Sessions and replay the same ReAct request with each.

Each prior turn reads seven synthetic logs in two tool rounds. The caller keeps the
entries that Jido returns. The filtered Session keeps messages, tool calls and results,
and request outcomes. The full Session also includes model and tool attempt records.
Compare the encoded byte counts and check that both Sessions give ReAct the same messages.
Both replays use a scripted model.

## Expected result

The default run replays the same messages and tool calls with a smaller history.

## Run and verify

Open this example in the Lab workbench at `/workbench/turn-memory-history`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/agent_operations/examples/turn_memory_history
```
