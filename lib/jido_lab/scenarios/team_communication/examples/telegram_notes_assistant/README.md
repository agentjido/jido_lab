# Telegram notes assistant

The host binds a separate Local file Realm to each fixture chat. A
Telegram message saves a text note. The host stops the agent and binds a
replacement to the same chat directory.

## Expected result

The original chat receives the stored note after the agent restarts.
The second chat receives a message that it has no note. An agent bound
to the second chat rejects a lookup from the original chat.

## Run and verify

Open `/workbench/telegram-notes-assistant`. The run shows both replies
and a scripted model review. ExUnit checks the reply destinations and
the actual text file. The Telegram adapter uses a fixture transport.

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/telegram_notes_assistant
```
