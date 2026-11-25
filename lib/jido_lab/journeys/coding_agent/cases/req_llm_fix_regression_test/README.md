# Fix a failing ReqLLM regression test

Send the ReqLLM issue to the coding agent and verify the edited revision with ExUnit.

The agent edits in the memory Realm. Select **Live LLM** in the header to
use the model saved in **Settings**. **Offline** uses scripted responses.
The harness checks the exact patch before running a fixed ExUnit suite
in a temporary directory and a child Elixir VM. The baseline must fail
the atom-key false test. The observed revision must pass all three tests.
The run also checks that the test file and the second source file stay
unchanged. The Elixir executable must be on PATH.

The offline verification also sends check requests through an agent tool.
An unknown check and a stale revision cause no Shell commands. The approved
check reads the exact edited bytes through Shell and runs the fixed ExUnit
suite on those bytes. A separate Realm read confirms the checked revision.

Use the Workbench **Test** tab or this command to run the offline check.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_fix_regression_test --only lab_verification
```
