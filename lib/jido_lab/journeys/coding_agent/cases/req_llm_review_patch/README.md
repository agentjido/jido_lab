# Reject a patch that weakens a test

Send a candidate diff that removes the assertion for an explicit false value.

The agent reads the test in a read-only memory Realm. Select **Live LLM**
in the header to use the model saved in **Settings**. **Offline** uses
scripted responses. The observer checks that the verdict rejects the diff
and cites the exact removed assertion. Then send a revision-checked write
to the running agent. Verify the Realm grant error and read back the
original bytes and revision through the host.

A repeat review uses a caller-owned Session. Its returned Thread entries
contain the call and result for the read tool. The running agent keeps
its existing Session.

The offline tests also queue a caller-owned review while the agent-owned
review is active. The script reuses a tool call ID for a denied edit in one
Session and a successful read in the other. Each Thread keeps its own result,
and a host read confirms that the file is unchanged.

Use the Workbench **Test** tab or this command to run the offline checks.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_review_patch --only lab_verification
```
