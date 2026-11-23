# Validate a chat delivery

Normalize a message from a local adapter and send its signal to a running
agent. Test how the adapter rejects a conflicting delivery ID.

## Expected result

The default run normalizes the input message and rejects a conflicting delivery ID.

## Run and verify

Open this example in the Lab workbench at `/workbench/chat-delivery`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/chat_delivery
```
