# Apply a corrected preference from memory

## Input

Two user IDs, a Mem0 fixture, an initial preference, and a later correction.

## Steps

1. Store the initial preference, then apply the user's correction.
2. Start a new conversation and give the user a task that depends on the preference.
3. Run the same task under the second user ID.

## Expected evidence

The first user's result uses the corrected preference. The second user's result contains zero entries from the first user's memory.
