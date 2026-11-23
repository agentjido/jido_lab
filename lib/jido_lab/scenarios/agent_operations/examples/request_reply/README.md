# Correlate a worker reply

Send a request to a Jido worker and verify that the reply carries the same ID.

This runnable version takes the request and reply check from the archived lab's
topology and shows it with one live worker. Compare it with the **Request and
reply topology** source entry for the earlier bus and worker group.

## Expected result

The default run correlates the reply with the original request.

## Run and verify

Open this example in the Lab workbench at `/workbench/lab-request-reply`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/agent_operations/examples/request_reply
```
