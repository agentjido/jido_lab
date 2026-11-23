# Compare a capture with a live file

Capture a workspace, edit its live file, then compare the two versions.

Capture the Workspace before editing the live file. The last step reads
both versions and checks that the capture still contains the original bytes.

## Expected result

The default run preserves the captured bytes after the live file changes.

## Run and verify

Open this example in the Lab workbench at `/workbench/compare-capture`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/document_work/examples/compare_capture
```
