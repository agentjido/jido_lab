# Coding session console

An interactive Harness session receives a fixture progress update and a
provider permission request. Jidoka UI renders these events. A reconnected
viewer renders the same sequence from the Harness journal.

## Expected result

The viewer sees the text, progress, and pending permission in order. The
denial routes to a Jido agent and back to the ACP process. The process
records the denial and leaves the proposed output file absent.

## Run and verify

Open `/workbench/coding-session-console` to see the rendered events and
the scripted model review. The default proof uses a local Elixir ACP
fixture.

```sh
mix test lib/jido_lab/scenarios/software_delivery/examples/coding_session_console
```
