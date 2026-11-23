# Recover a lost check reply

Send `coding.check.run` with a request ID assigned by the caller. The memory
Realm runs a Lua check that reads the ReqLLM fixture and increments a run
counter in the Realm. Drop the first reply at the scenario boundary.

Send the same request again. Read the run record and counter through the
Realm host. The reply must identify the same completed run and the counter
must stay at one. Reuse the ID with a different execution mode and verify
that Realm rejects it as a request conflict.

Run the Workbench **Test** tab or use the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_recover_check_reply --only lab_verification
```
