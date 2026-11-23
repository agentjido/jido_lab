# Apply an Ash actor policy to a Jido action

## Input

A listing owner, a second actor, and a new price.

## Steps

1. Call the generated action with the second actor.
2. Repeat with the owner.
3. Read the stored price after each call.

## Expected evidence

Ash denies the second actor and persists the owner's update.
