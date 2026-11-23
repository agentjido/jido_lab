# Rebuild approved action receipts from an event log

Publish eight deliveries to a local Jido Signal Bus. Each delivery has a
Signal ID and an upstream event ID. Two deliveries repeat upstream events.
A fresh agent reads the retained log in cursor order and rebuilds the
approved action history. It links each completion to an earlier approval
for the same action and revision.

## Expected result

Two builds from the same log return the same two receipts, each with its
approval event, reviewer, and revision. Duplicate deliveries add zero
receipts. A stale completion and a completion without an approval remain
outside the history. If two deliveries use one event ID with different
data, the rebuild returns a conflict and no receipts.
An incomplete approval also stops the rebuild.

The Bus log stays in memory for one proof. Each rebuild starts a fresh
agent while the Bus continues to run. The agent only reads history.
A scripted model reviews the reported results.

## Run and verify

Open `/workbench/audit-receipts`. Select **Run scenario**. Open **Test** and
select **Run tests** for the ExUnit checks.

```sh
mix run -e 'IO.inspect(Jido.Lab.AuditReceipts.exercise())'
mix test lib/jido_lab/scenarios/review_and_approval/examples/audit_receipts
```
