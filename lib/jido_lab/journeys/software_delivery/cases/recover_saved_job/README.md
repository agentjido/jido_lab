# Recover a saved coding job

Run a local Harness ACP worker and save its proposed README change in the
Realm. Compare the file before and after the review turn in the same
session. Save the artifact digest, base commit, session ID, and both turn
IDs in Ash. Stop the agent and reopen SQLite. A changed artifact fails
acceptance and leaves the Git head unchanged. Restore the original bytes.
A fresh Harness session reads the saved artifact. A scripted Jido AI
review returns the digest observed in that turn. Verify the independently
read bytes, resulting commit, and changed path before publishing it.

The GitHub fixture records one draft with the same commit after replay.
Live setup needs an ACP provider, a Realm checkout with the candidate branch,
durable Ash storage, and a GitHub Connect lease with draft creation access.

```sh
mix test lib/jido_lab/journeys/software_delivery/cases/recover_saved_job
```
