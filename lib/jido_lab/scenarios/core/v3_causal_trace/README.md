# Follow a trace through two workers

## Input

One traced input signal and two local worker agents.

## Steps

1. Send the traced signal.
2. Collect worker signals and the final reply.
3. Compare their trace and causation IDs.

## Expected evidence

One trace ID spans the exchange. Each causation ID points to its parent signal.
