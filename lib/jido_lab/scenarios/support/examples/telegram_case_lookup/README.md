# Telegram case lookup

Two Telegram accounts request the same case in separate fixture chats.
The agent's `chat do` block declares the Telegram connection. The Chat
plugin admits each message from an allowed chat. The agent maps the sender
to a fixture identity, passes it to the generated AshJido lookup action,
and sends the reply through the Chat plugin.

## Expected result

The case owner receives the subject and status in their chat. The other
account receives a generic response in its own chat. Ash controls access
to the record.

## Run and test

Select **Run scenario** to see both signal payloads and compare the expected
replies with those sent by the agent. Open **Test** and select **Run tests** to
verify the same exchanges. The tests use the Telegram adapter, an in-memory
Ash store, and a fixture transport.

```sh
mix test lib/jido_lab/scenarios/support/examples/telegram_case_lookup
```
