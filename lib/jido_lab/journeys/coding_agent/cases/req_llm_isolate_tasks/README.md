# Isolate two tasks in Realm

Start two instances of the Coding Agent. Give each instance a separate memory
Realm with the same ReqLLM fixture. Read and edit the same relative path on
both agents. Host reads confirm that the first edit leaves the second copy
at its initial revision and that the second edit preserves the first copy.

Send `realm.close` to the first agent. Check that its Realm rejects reads.
The second agent must still return its own bytes and revision through the
same `:work` binding name.

Run the Workbench **Test** tab or use the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_isolate_tasks --only lab_verification
```
