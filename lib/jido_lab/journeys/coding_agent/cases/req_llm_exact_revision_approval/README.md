# Approve an exact revision

Send a patch proposal to the coding agent with the revision it read from its
memory Realm. A second writer changes the file before approval.

Approve the old proposal. The agent rejects it, and a host read confirms the
second writer's bytes and revision. Read again, propose the fix for the current
revision, and approve it. Verify the exact file change through the host. Replay
the approval and check the duplicate receipt and final revision.

Run the Workbench **Test** tab or use the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_exact_revision_approval --only lab_verification
```
