# Recover a work cell after a budget cut

Scripted inference returns each purchase quote with its budget revision.
Two Holon workers reserve part of the budget and write their purchase
requests to Realm. Stop one worker after it saves the request and before
it completes its inbox entry. Reduce the budget and recover the worker.

The replacement reads the same Realm artifact and completes the same
inbox entry. The workers keep the original quotes. Authorization checks the
current Ash budget. The second reservation exceeds that budget and waits
for a revisioned UI approval. The supplier fixture records one request
per approved reservation and the Ash ledger balances. Subscribe to the
Holon Signal Bus before releasing the worker. The two completion signals
name the same inbox entry and correspond to separate saved outcomes.

The supplier uses a GitHub issue queue through Jido Connect. The scenario
can supply a different connection, scoped credential lease, and transport
for a dedicated live queue.

```sh
mix test lib/jido_lab/journeys/work_systems/cases/recover_work_cell
```
