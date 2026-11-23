# Reject a turn before it commits

Check that an accepted request can fail without advancing the agent revision.

This is the precommit case from the older **Failure outcomes and directives** example.
Compare the turn status and the committed agent snapshot.

## Expected result

The default run fails the turn and preserves the committed state.

## Run and verify

Open this example in the Lab workbench at `/workbench/old-jido-failed-turn`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/agent_operations/examples/failed_turn
```
