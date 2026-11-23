# Telegram FAQ bot

The Telegram adapter normalizes an addressed `faq: hours` message. The
Chat plugin admits the message and sends the agent's reply after its turn.

## Expected result

The fixture transport receives one reply in the original chat, with a
reference to the original message. Replay and an unrelated message produce
no reply. The plugin rejects a message from outside the configured room.
Replay protection lasts for the agent process in this example.

## Run and verify

Open `/workbench/telegram-faq-bot` and select **Run example** to see the
input signal and the expected and observed replies. Select **Test** to run the
ExUnit checks. The default run uses a fixture transport and no Telegram account.

```sh
mix test lib/jido_lab/scenarios/support/examples/telegram_faq_bot
```
