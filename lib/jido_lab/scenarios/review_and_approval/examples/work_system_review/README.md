# Choose what happens after a failed review

Follow the work-system story to the owner’s decision and see the result of each choice.

The work cell writes a release note without a risk section. Follow the same story
definition used by the standalone simulation. You can request a revision or end
the run. Compare the recorded steps and final state.

## Expected result

The default run requests a revision after review and accepts the corrected note.

## Run and verify

Open this example in the Lab workbench at `/workbench/work-system-review`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/review_and_approval/examples/work_system_review
```
