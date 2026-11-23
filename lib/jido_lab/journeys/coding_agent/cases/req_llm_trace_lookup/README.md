# Trace ReqLLM key lookup

Ask the coding agent to find and explain the atom-key branch of get_raw/3.

The model fixture directs the real agent to search and read in a read-only memory Realm. The observer verifies each cited line against the source and checks that both fixture files stayed unchanged.

Run the Workbench **Test** tab or run the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_trace_lookup --only lab_verification
```
