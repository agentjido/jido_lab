# Recover from a multi-file edit conflict

Send the coding agent a patch that renames an option in its definition and
caller. An independent host write changes the caller after the agent reads it.

The agent edits the definition, detects the stale caller, and restores the
definition using the revision it just wrote. A host read verifies the original
definition and the competing caller edit. Read both files again and send a new
patch. Verify both renamed files and confirm the unrelated source stays intact.

The scripted inference test sends the same patch as an agent tool call. A
memory Realm fixture pauses after the first write succeeds. A second writer
changes both files while the tool waits. The model receives the unresolved
definition in the rollback result. Independent Realm reads verify that both
host changes survive.

Run the Workbench **Test** tab or use the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_multi_file_conflict --only lab_verification
```
