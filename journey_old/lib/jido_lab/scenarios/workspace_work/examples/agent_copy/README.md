# Copy a workspace file with a Jido agent

Send a signal to a Jido agent. Its action runs a virtual copy command.

The first step reads `/input.txt` from a temporary Realm. The next step
sends a signal to a Jido agent. Its action runs `cp` through Realm.
The last step reads `/report.txt` directly and compares it with your input.

## Expected result

The default run copies the original bytes to the report.

## Run and verify

Open this example in the Lab workbench at `/workbench/agent-copy`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/workspace_work/examples/agent_copy
```
