# Coordinate workers through shared files

Send a post signal to one agent and a review signal to a second agent. Both
agents use files in the same local workspace.

## Expected result

The default run reads the observation in a second worker and writes its review.

## Run and verify

Open this example in the Lab workbench at `/workbench/workspace-shared-board`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/workspace_work/examples/shared_board
```
