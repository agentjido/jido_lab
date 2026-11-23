# Move a Folio inbox item into a project

Send a triage signal to a running agent. Its route uses a generated AshJido
action to assign the item. Then read the Ash relationship to check the result.

## Expected result

The default run assigns the original inbox item to the selected project.

## Run and verify

Open this example in the Lab workbench at `/workbench/ash-folio`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/customer_coordination/examples/folio_triage
```
