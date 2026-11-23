# Fan out work on a local signal bus

Publish one work signal. The Bus client plugin delivers it to each subscribed
agent. Check each agent's state for the task.

## Expected result

The default run delivers the work signal to both subscribers.

## Run and verify

Open this example in the Lab workbench at `/workbench/lab-bus-swarm`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/agent_operations/examples/bus_swarm
```
