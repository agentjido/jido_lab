# Roll back a worker definition during rollout

Store two trusted worker definitions in Realm. Approve the version 2 digest
through Jido UI and a Loom approval. Replace the canary at its existing
Jido address. Keep the control worker on version 1.

The canary's queue probe fails on version 2. A replacement against the
wrong expected definition leaves version 2 in place. Roll back to version 1
at the same address and check the queue route again. An old activation's
completion leaves the Ash job pending. The active worker completes it once.
Submit a final probe with result handoff and release the caller handle. Read
the exact result at the passivated address. Acknowledge it before the next
probe.

The offline case uses local files, SQLite for audit and job state, and Jido
ETS for the worker definitions across activations. A live deployment supplies
a persistent worker runtime and a trusted Catalog for its definition
artifacts. The Studio operator view remains in the ranked map for later.

```sh
mix test lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout
```
