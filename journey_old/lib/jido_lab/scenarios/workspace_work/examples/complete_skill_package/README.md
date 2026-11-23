# Load a complete skill package

Inspect the bundled Jido or Tutor skill and read one reference.

Jido loads the root instructions first. The shared Jido Work loader then lists
the package resources and opens one reference. The last step checks that the
resource loader refuses a path outside the selected package.

## Expected result

The default run reads the Jido package and refuses a path outside it.

## Run and verify

Open this example in the Lab workbench at `/workbench/workspace-skill-package`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/workspace_work/examples/complete_skill_package
```
