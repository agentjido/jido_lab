# Repair a calculator and verify it through Jido Shell

Run a scripted ReAct agent that loads a skill and repairs a file in Jido VFS.

Select the fault in `add/2`. A scripted model asks the Jido ReAct agent to load the
`jido` skill and its command reference. The agent reads the source, replaces one
faulty expression, and reads the result with `cat` through Jido Shell. The last
step uses Jido Shell again and checks the entire file against the expected source.
Each run has its own in-memory workspace.

## Expected result

The default run reads the repaired implementation through Jido Shell.

## Run and verify

Open this example in the Lab workbench at `/workbench/calculator-repair`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/software_delivery/examples/calculator_repair
```
