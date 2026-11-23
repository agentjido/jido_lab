# Durable goals coach

A Jido agent uses an AshJido persistence store for its goal. The host changes
the goal, stops the agent, and activates a replacement at the same address.

## Expected result

The first check-in after restart asks about the revised goal. A blank update
fails and leaves the original goal in the checkpoint. The proof uses the Ash
ETS data layer, which survives the agent restart in the running BEAM.

## Run and verify

Open `/workbench/durable-goals-coach`. The default run shows the two prompts
and a scripted model response that reviews the result. Select **Verify example**
or run:

```sh
mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/durable_goals_coach
```
