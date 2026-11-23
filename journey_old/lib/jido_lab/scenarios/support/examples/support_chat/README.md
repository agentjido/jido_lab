# Support Desk chat

Chat with a durable support agent, inspect the tools it used, and manage a local queue.

1. Select a customer and describe a printer problem. The desk checks the request and the reply before it saves the exchange.
2. Wait eight seconds for the agent to go offline. Send a follow-up and compare the process ID, agent ID, and saved revision.
3. Ask for a person. Check the tool used, then select **Request human support** to add the ticket to the local queue.
4. Select **Mark resolved** to remove the ticket from the queue. Switch customers to see a separate history.

## Expected result

The default run reads an unused fixture ticket and its agent and queue state.

## Run and verify

Open this example in the Lab workbench at `/workbench/support-desk`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/support/examples/support_chat
```
