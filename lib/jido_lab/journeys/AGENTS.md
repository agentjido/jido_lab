# Lab scenario instructions

Use the [integration journey map](../../../docs/integration-journey-map.md)
to find the use case and SDK contract. Add a scenario when it proves a
contract or a failure case that the current scenarios do not cover.

Put each scenario directly under `lib/jido_lab/journeys/<journey>/cases/`.
Use lowercase folder names with underscores. Assign each stable scenario ID
to one use case in the [journey index](../journeys.exs). If a scenario shows
agent topology or managed room lifecycle, keep its worker definitions in the
journey and show where the primary agent interacts with them.

Each runnable folder contains:

- `scenario.ex` with one entry module that uses `Jido.Lab.Scenario`. Put the
  stable ID and short summary in `definition:` or `definition/0`.
- `README.md` with the scenario title in the first heading. Describe the
  integration, input, expected evidence, prerequisites, and test command.
- A Workbench Source link to the journey agent. Set `primary_agent` with its
  `:module` and source `:file`. Use `sources:` to include `agent.ex` and
  related files. Give the previews unique names within the scenario.
- `scenario_test.exs` with at least one check that runs the default fixture
  and verifies the outcome in the guide. Keep sample data and expectations
  with the scenario. Use the journey folder for fixtures that several of its
  scenarios share.

## Signal steps and evidence

1. Use `setup/1` to start a fresh agent through `Jido.Lab.Runtime`, prepare
   isolated fixtures, and record the starting state when needed. Put the
   running agent under `:agent` in the step state. Use `close/1` to release
   resources when the run ends.
2. Use [`%Step{}`](../scenario/step.ex) in `steps/0` for calls to the
   agent runtime. Each step has a label, an inbound signal, and an
   `observe` callback. Use the package's signal constructor when it
   supplies one. Build the signal from run state when it needs data from
   an earlier step. For a package ingress such as Chat, use a step that
   calls that ingress and records the delivered signal and observed effect.
3. Use multiple steps when one observed result supplies the next signal's
   input. The [concurrent edit case](coding_agent/cases/req_llm_preserve_concurrent_edit/scenario.ex)
   carries the observed revision from read to write. Use one step when
   there is one inbound request. Tool calls inside that request are part
   of the agent turn.
4. In `observe`, check the public reply or measure the actual effect through
   an independent read. Use the file revision, stored record, captured
   delivery, or other evidence that proves the outcome. Use
   `observe_error` when the signal must fail, and verify the error and the
   resulting state. Record the signal type and the observed result in Evidence.

Use the same signal boundary in the Workbench and the default fixture test.
For an agent-owned Chat connection, declare it with `chat do` and admit
messages through `Jido.Chat.Plugin.ingest/3`. Use `Agent.cmd/3` and direct
Action calls in focused tests where those calls are the subject of the test.

Use scripted inference when the scenario needs a model response or tool
request. Run the real Jido integration and use its behavior to decide pass
or fail. For tool calls, check dispatch, the observed effect or rejection,
and the result returned to the correct turn when those behaviors are part
of the contract. Check reply fields and values that the public contract
specifies.

Tag the repeatable workbench tests with `:lab_verification`. Give slower or
live-provider checks their own `:stress` or `:live` tag and leave them out of
`:lab_verification`. ExUnit owns the verification verdict.

From the Lab root:

```sh
mix test lib/jido_lab/journeys/<journey>/cases/<scenario>
mix test lib/jido_lab/journeys/<journey>/cases/<scenario> --only lab_verification
```

## Planned scenarios

Use the same folder, README, and journey index. In `scenario.ex`, use
`Jido.Lab.Scenario, status: :planned` with a stable ID and summary.
Record **Input**, **Steps**, and **Expected evidence** in the README. Use
`follow_up_to` for a parent ID and `source_url` for a source template.
Add runtime callbacks and ExUnit tests when you implement the scenario.
Keep the folder and ID and remove the `:planned` status.

## Source previews

Register source-only examples in [the reference manifest](../../../priv/references/index.json).
The Source Archives journey displays these entries without runnable code.
