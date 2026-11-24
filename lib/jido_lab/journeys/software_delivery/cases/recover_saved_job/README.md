# Recover a saved coding job

Run a local Harness ACP worker and save its proposed README change in the
Realm. Compare the file before and after the review turn in the same
session. Save the artifact digest, base commit, session ID, and both turn
IDs in Ash. Stop the agent and reopen SQLite. A changed artifact fails acceptance and leaves
the Git head unchanged. Restore the original bytes and accept them. Verify
the exact resulting commit and changed path before publishing it.

The GitHub fixture records one draft with the same commit after replay.
Live setup needs an ACP provider, a Realm checkout with the candidate branch,
durable Ash storage, and a GitHub Connect lease with draft creation access.

```sh
mix test lib/jido_lab/journeys/software_delivery/cases/recover_saved_job
```
