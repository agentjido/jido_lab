# Lab scenario instructions

Create one folder in an unnumbered source group. Use lowercase folder names
with underscores. Add each stable scenario ID to one use case in the
[journey index](../journeys.exs).

Each runnable folder contains:

- `scenario.ex` with one module that uses `Jido.Lab.Scenario`. Use a short
  module name such as `Jido.Lab.TelegramFileIntake`. Use extra namespace
  levels when they follow the scenario folder hierarchy. Choose journeys and
  use cases by the user goal. The module and source folder can stay the same.
- `README.md` with the scenario title in the first heading. Describe the
  purpose, expected result, requirements, limitations, and test command.
- A Jido agent definition that readers can find in **Source**. Give
  `definition/0` a `primary_agent` with its `:module` and source `:file`.
  Use `:focus` to identify the definition in a file with several modules.
  Put new scenario-owned definitions in `agent.ex` when there is one main agent.
  Use `sources:` for shared definitions. Source preview names must be unique
  within an example. Keep tools, templates, and fixtures with their example.
- At least one `*_test.exs` that runs the default fixture and asserts the
  outcome the README promises. Check actual state, files, or recorded
  effects where the scenario promises them. Include failure, restart, replay,
  or load cases when they are part of the example.

Use a stable `id` and short `summary` in `definition/0`. Add package names,
fixture labels, input fields, or a `Jido.Lab.Web` LiveView when needed. Use
`setup/1`, `steps/0`, `commands/0`, and `close/1` for the guided run. Cleanup
belongs to the process that owns the resource. Use temporary paths and local
fixtures in the default test run.

## Agent inputs

- Start the agent before sending the first signal. Keep the agent running
  across steps that depend on its state. Use `Jido.Lab.Runtime` for normal
  Lab agents and stop them when the run completes, fails, or stops.
- Define named routes for scenario inputs. Drive the demonstrated behavior
  through a Jido signal to the running agent. Use the runtime call, cast, or
  submit API, or the package ingress API that delivers the signal. Use the
  declared signal constructor when the route provides one.
- Use the same agent boundary in the guided run, an interactive view, and
  the default fixture test when they demonstrate the same behavior. For a
  Chat connection owned by the agent, declare it with `chat do` and admit
  messages through `Jido.Chat.Plugin.ingest/3`.
- Keep fixture setup, cleanup, and independent checks in the scenario.
  Use `Agent.cmd/3` and direct calls to Actions or package APIs in focused
  tests when those calls are the subject of the test. The runnable example
  exercises its agent through the runtime.
- Show the input signal or its route and the observable outcome in Evidence.
  Link to the agent definition or route when it helps readers follow the run.

Tag the repeatable workbench tests with `:lab_verification`. Give slower or
live-provider checks their own `:stress` or `:live` tag and leave them out of
`:lab_verification`. ExUnit owns the verification verdict.

From the Lab root:

```sh
mix test lib/jido_lab/scenarios/<source_group>/<example>
mix test lib/jido_lab/scenarios/<source_group>/<example> --only lab_verification
```

## Planned scenarios

Use the same folder, README, and journey index. In `scenario.ex`, use
`Jido.Lab.Scenario, status: :planned` with a stable ID and summary.
Record **Input**, **Steps**, and **Expected evidence** in the README. Use
`follow_up_to` for a parent ID and `source_url` for a source template.
Add runtime callbacks and ExUnit tests when you implement the scenario.
Keep the folder and ID and remove the `:planned` status.
