# Resume a pending approval after restart

Read a file revision and send a patch proposal to the Coding Agent. Save the
pending state with `Jido.Persistence.File` and stop the running agent. Load
the saved record and start a new process with the same agent ID and Realm.

Send the approval. It applies the exact stored patch and saves the decision.
Try to save from the earlier checkpoint with a higher proposed revision.
The File Store refuses the stale write. Replay the approval and read the
file and checkpoint to confirm one patch ID, one applied decision, and one
resulting file revision.

The guided run uses a temporary checkpoint directory and an isolated memory
Realm. The **Test** tab also runs a scripted ReAct tool review on the same
Coding Agent definition with a file-only Realm binding. The test restarts the
Jido instance with the saved wait. A mismatched approval leaves the file
unchanged. The matching approval completes the original AI request and
records one edit to the revision returned by its read tool. The program Realm
binding currently requires a process ID, which durable turns reject.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_resume_approval --only lab_verification
```
