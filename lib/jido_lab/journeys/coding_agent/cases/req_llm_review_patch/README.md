# Reject a patch that weakens a test

Send a candidate diff that removes the assertion for an explicit false value.

The model fixture directs the agent to read the test in a read-only memory
Realm. The observer checks that the verdict rejects the diff and cites the
exact removed assertion. Then send a revision-checked write to the running
agent. Verify the Realm grant error and read back the original bytes and
revision through the host.

Run the Workbench **Test** tab or run the following command.

A repeat review uses a caller-owned Session. Its returned Thread entries
contain one tool exchange. The running agent keeps its existing Session.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_review_patch --only lab_verification
```
