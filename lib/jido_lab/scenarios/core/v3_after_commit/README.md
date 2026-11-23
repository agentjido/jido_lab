# Inspect a failure after commit

## Input

A state update followed by an effect that reports an error.

## Steps

1. Submit the update.
2. Wait for the effect result.
3. Read the committed revision.

## Expected evidence

The state update is committed and the effect reports a separate failure.
