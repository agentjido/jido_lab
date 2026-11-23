# Fix a failing ReqLLM regression test

Send the ReqLLM issue to the coding agent and verify the edited revision with ExUnit.

The agent edits in the memory Realm using scripted inference. The harness checks the fixture source bytes before running a fixed ExUnit suite in a temporary directory and a child Elixir VM. The baseline must fail the atom-key false test. The observed revision must pass all three tests. The run also checks that the test file and the second source file stayed unchanged. The Elixir executable must be on PATH.

Run the Workbench **Test** tab or run the following command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_fix_regression_test --only lab_verification
```
