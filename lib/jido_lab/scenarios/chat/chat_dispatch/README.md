# Route a reply to the original chat thread

## Input

Two rooms with the same provider message ID and one requested reply.

## Steps

1. Normalize both incoming messages.
2. Build a SendMessage signal.
3. Dispatch through a local adapter that records the request.

## Expected evidence

The recorded room, reply target, and request ID match the chosen conversation.
