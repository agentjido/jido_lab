# Discord–Telegram bridge

Route messages both ways through Jido Chat and inspect the room agent reply.

Start the room and send a message from either endpoint. The other endpoint
receives the message. The Jido room agent replies to both endpoints.
Run the checks to verify both routes and then replay a delivery ID.
The endpoints run in this Lab process tree. They do not connect to Discord
or Telegram. Guided checks start and close a separate room.

## Expected result

The default run routes both ways and suppresses a repeated delivery.

## Run and verify

Open this example in the Lab workbench at `/workbench/discord-telegram-bridge`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/chat_bridge
```
