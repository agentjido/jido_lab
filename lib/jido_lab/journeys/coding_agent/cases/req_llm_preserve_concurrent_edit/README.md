# Preserve a concurrent edit

Read the source, reject a stale edit, then read again and retry.

After the first read, the harness acts as a second writer and edits the module documentation. The agent sends a revision-checked write based on its first read. The stale write must fail. After a fresh read, the final file must contain both the documentation change and the requested fix. The second fixture file must stay unchanged.

The offline test also sends an AI request. The fixture waits while the second
writer edits the file. The next model call receives the conflict through the
tool result. A fresh read supplies the revision for the retry. A separate
Realm read checks that the result retains both changes.

Run the Workbench **Test** tab or run the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_preserve_concurrent_edit --only lab_verification
```
