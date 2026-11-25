# ReqLLM verified patch

Send `jido.ai.request` to the coding agent with a small ReqLLM issue.
The `agent.ex` file declares the Realm, ReAct instructions, and four
Realm file tools. Jido AI runs the reasoning turn and records the tool calls.
A seeded regression in `get_raw/3` discards an explicit `false` value. The
agent can list files, finds and reads the function, then uses the source
revision to apply the edit inside its `work` Realm.

Select **Run scenario**. Setup reads both fixture files from the Realm. The
step sends one Jido AI request with the issue and the selected model options.
It reads the files again through the Realm after the signal call returns.
Evidence shows the input, starting revision, expected change, observed
revision, and diff. The check compares the parsed source with the expected
fix and checks the second file byte for byte. It uses the files in Realm
to decide whether the run passed. It does not execute the edited code.

The fixture uses a source file from ReqLLM commit `0e49ee99` with a seeded
regression. Each run starts a fresh memory Realm. Select **Offline** in
the Lab header to use the scripted replies from `PatchFixture`. Select
**Live LLM** in the header to use the model saved in **Settings**. Jido AI
runs the real Realm tools in both modes.

## Test

`scenario_test.exs` contains both modes. The Workbench **Test** tab checks
the expected patch, a run with no file change, and recovery after inference
fails following a successful edit. The retry checks the same issue with a
new signal. It reads the existing fix without a second edit. The test
checks the saved Thread and the actual model input for exclusion of the
failed request. Run the live check explicitly to verify the patch and
Realm cleanup with LM Studio.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_verified_patch --only lab_verification
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_verified_patch --only live
```

The live check uses LM Studio at `http://127.0.0.1:1234/v1` and model
`lfm3-1.7b`. Set `LMSTUDIO_BASE_URL` or `JIDO_LAB_CODING_MODEL` to override
these values.
