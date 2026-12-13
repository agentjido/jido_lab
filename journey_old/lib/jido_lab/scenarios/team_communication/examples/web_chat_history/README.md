# Web chat with history

A managed Chat Runtime room stores message history. A viewer disconnects
from notifications while another message arrives. It subscribes again and
uses stored history to rebuild a Jidoka UI surface.

## Expected result

The first surface shows one message. After reconnect, the surface shows
the three messages in order, once each. The host rejects history access
for the second account because it has no membership in the room. That
account opens its own viewer and gets an empty transcript.

## Run and verify

Open `/workbench/web-chat-history` to see both rendered surfaces and the
scripted model review. The fixture uses the Chat Memory storage adapter and
the Jidoka UI text renderer.

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/web_chat_history
```
