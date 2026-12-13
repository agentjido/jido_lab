# Roll back a worker definition during rollout

Store two trusted worker definitions in Realm. Approve the version 2 digest
through Jidoka UI and a Loom approval. Replace the canary at its existing
Jido address. Keep the control worker on version 1.

The canary's queue probe fails on version 2. A replacement against the
wrong expected definition leaves version 2 in place. Roll back to version 1
at the same address and check the queue route again. A scripted model tool
reads the worker's identity through a real probe signal. Hold the version 2
receipt and deliver it after rollback. Its activation leaves the Ash job
pending. A new probe from the current activation completes the job once.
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
