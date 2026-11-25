# Isolate two tasks in Realm

Start two instances of the Coding Agent. Give each instance a separate memory
Realm with the same ReqLLM fixture. Read and edit the same relative path on
both agents. Host reads confirm that the first edit leaves the second copy
at its initial revision and that the second edit preserves the first copy.

Send `realm.close` to the first agent. Check that its Realm rejects reads.
The second agent must still return its own bytes and revision through the
same `:work` binding name.

The scripted inference test holds two model turns after they read the same
initial revision. Both use the same tool-call IDs. The second turn stays
open while the first finishes and closes its Realm. It then edits its own
file. Independent reads verify the two versions.

Run the Workbench **Test** tab or use the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_isolate_tasks --only lab_verification
```
