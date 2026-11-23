# Refuse a command in a read-only workspace

Try a command through the public Workspace API and check that no file appears.

This scenario expects a policy denial. The run passes only if Workspace
denies the selected command and the file tree stays empty.

## Expected result

The default run denies a write and leaves the file tree empty.

## Run and verify

Open this example in the Lab workbench at `/workbench/read-only`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/workspace_work/examples/read_only
```
