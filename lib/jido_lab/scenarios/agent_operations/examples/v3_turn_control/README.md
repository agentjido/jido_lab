# Cancel a turn and check admission

## Input

A paused action and two requests for an agent with a bounded queue.

## Steps

1. Hold the first turn at a known checkpoint.
2. Submit work to the full queue.
3. Cancel the first turn and inspect the next admitted turn.

## Expected evidence

The receipt labels show which request was cancelled, rejected, or admitted.
