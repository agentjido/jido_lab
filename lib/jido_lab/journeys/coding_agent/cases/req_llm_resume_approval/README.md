# Resume a pending approval after restart

Read a file revision and send a patch proposal to the Coding Agent. Save the
pending state with `Jido.Persistence.File` and stop the running agent. Load
the saved record and start a new process with the same agent ID and Realm.

Send the approval. It applies the exact stored patch and saves the decision.
Try to save from the earlier checkpoint with a higher proposed revision.
The File Store refuses the stale write. Replay the approval and read the
file and checkpoint to confirm one patch ID, one applied decision, and one
resulting file revision.

The case uses a temporary checkpoint directory and an isolated memory Realm.
Run the Workbench **Test** tab or use the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_resume_approval --only lab_verification
```
