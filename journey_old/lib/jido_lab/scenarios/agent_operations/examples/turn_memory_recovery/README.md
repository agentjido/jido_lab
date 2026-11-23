# Recover a committed reply after caller loss

Exit the submitting process while ReAct is running, then retrieve the retained reply.

The scripted model pauses after Jido starts the turn. The scenario exits the submitting
process, checks that it exited, and releases the model. Try the default submission first.
Then enable result handoff and use the same Agent Address and turn ID to read the saved reply.
Acknowledge the result to reopen the agent for new work. The fixture store lives in this Lab node.

## Expected result

The default run retains the committed reply until acknowledgement.

## Run and verify

Open this example in the Lab workbench at `/workbench/turn-memory-recovery`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/agent_operations/examples/turn_memory_recovery
```
