# Preserve a concurrent edit

Read the source, reject a stale edit, then read again and retry.

After the first read, the harness acts as a second writer and edits the module documentation. The agent sends a revision-checked write based on its first read. The stale write must fail. After a fresh read, the final file must contain both the documentation change and the requested fix. The second fixture file must stay unchanged.

Run the Workbench **Test** tab or run the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_preserve_concurrent_edit --only lab_verification
```
