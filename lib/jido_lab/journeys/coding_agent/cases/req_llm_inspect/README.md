# Inspect ReqLLM source

Start a run and use **Run next step** or **Run remaining steps**. Each step
sends one Realm file signal to the coding agent and checks its result.

1. List `lib` and check that it contains the ReqLLM module file and directory.
2. Search for `def get_raw` and check that only `map_access.ex` matches.
3. Read the path from the search reply. Check the source and revision against
   a host read and verify that the two fixture files stayed unchanged.

Evidence records each signal and the result it checked.

The fixture contains two files in memory. This scenario uses the agent's
read path and needs no model. The verified patch scenario uses the same
agent and takes the next step by editing the source.

Run the Workbench **Test** tab or use:

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_inspect --only lab_verification
```
