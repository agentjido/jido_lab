# Trace ReqLLM key lookup

Ask the coding agent to find and explain the atom-key branch of get_raw/3.

The agent uses search and read tools in a read-only memory Realm.
The observer verifies each cited line against the source. It also reads
the committed Jido Thread and matches each tool result to its call ID.
Both fixture files must stay unchanged.

The first step follows the Workbench inference mode. Select **Live LLM**
to use the configured model. The second step always uses a fixture.

A second request returns a fixture inference error. The Thread records the
failure and excludes that request from later context. Both Realm files stay
unchanged.

The offline verification also splits the read arguments into provider deltas.
The test checks the assembled call, the exact result presented to the model,
and the stream signals. A simulated connection drop after partial output
leaves a failed Thread request and excludes its entries from model context.

Run the Workbench **Test** tab or use this command.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_trace_lookup --only lab_verification
```
