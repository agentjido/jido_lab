# Resume a web chat from its last saved event

## Input

Two authenticated users, two chats, and a scripted reply with three streamed events.

## Steps

1. Disconnect the first browser after it receives the first event.
2. Reconnect as the same user with its saved event position.
3. Attempt to open that chat as the second user.

## Expected evidence

The first browser displays all three events in order, once each. The second user receives zero events from the first user's chat.
