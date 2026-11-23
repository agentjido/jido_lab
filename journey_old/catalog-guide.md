# Jido Lab

Jido Lab is an internal Phoenix LiveView app for small, runnable Jido
examples. Use it to document workflows, inspect integrations, and reproduce
edge cases with controlled inputs.

## Start the lab

From the Jido workspace root, with Elixir 1.19 or later and Erlang/OTP 27 or
later:

```sh
cd jido_lab
mix setup
mix phx.server
```

`mix setup` installs the Mix dependencies. The default examples use
Elixir fixtures and run without service credentials. Harness and
repository examples use Git when they check commits or worktrees.
The [backlog plan](../docs/plans/finish-example-backlog-goal.md) lists the
requirements for new examples.

Open [Jido Lab](http://127.0.0.1:4000). To use a different port, start with
`PORT=4016 mix phx.server` and open port 4016 in the browser.

The app binds to loopback. Core, Chat, Realm, and Connect use workspace
checkouts. Use Chat V3 with Core V3. Use the Connect V3 umbrella for
core and its providers. AshJido uses a pinned V3 Git revision.
The Lab overrides the transitive Core pin and keeps JSV at 0.28, which
uses IDNA 8. The lockfile records the resolved versions of the remote
dependencies.

The current examples use local fixtures, including Ash ETS storage, a
local Chat adapter, and Connect catalog metadata.

## Set the default model

Open **Settings** in the Lab. Choose **LM Studio** and enter the model ID
shown by the local server, or choose **Hosted via ReqLLM** and enter a
`provider:model` ID. Select **Save settings**, then **Test saved model** to
send one short request. The Lab uses the saved model for the next chat
message that needs inference.

Put provider keys in `.env` beside `mix.exs`. See [the env example](../.env.example)
for keys and optional model defaults. Restart Phoenix after editing `.env`.
Exported environment variables take precedence over `.env`. The saved model
takes precedence over the defaults in `.env` and persists across restarts.
The settings file contains the mode and model ID. Scenarios call
[`Jido.Lab.Inference.generate_text/2` or `stream_text/2`](../lib/jido_lab/inference.ex)
with a prompt or chat messages and optional ReqLLM options. The Lab supplies
the active model and returns the ReqLLM response. An offline selection returns
`{:error, :offline}`.

```elixir
{:ok, response} = Jido.Lab.Inference.generate_text("Say hello", max_tokens: 60)
ReqLLM.Response.text(response)

{:ok, stream} = Jido.Lab.Inference.stream_text("Say hello")
Enum.each(ReqLLM.StreamResponse.tokens(stream), &IO.write/1)
```

The listing chat sends the current title, price, and recent messages to the
selected model. Price changes use the form or a command such as
`set price to $25.00`. Choose **Offline commands** to use the example locally
without an inference request.

## Browse and run examples

The home page lists journeys by user goal. Open a journey, choose a use case,
and open a scenario. The Journey explorer follows you through those pages.
Use the chevrons to expand or collapse branches. A direct scenario link opens
its parent branches.

Search from the explorer by journey, use case, scenario, or package name.
Enter two package names to find scenarios that match both. Use the scenario
type filter to narrow the results. The URL retains the search and type.
The home page groups matching scenarios under their journeys and use cases.

The selected scenario shows its packages and source files in the explorer.
Use the middle pane to run the scenario or read its guide. The **Evidence**
pane shows recorded results. Open a source file beside the result, or select
**Source** for a full-width view. Evidence can link to a line of source.

Use the **Interactive** type filter to find scenarios with their own LiveView.
In the Ash listing example, ask for the current price or send
`set price to $25.00`. You can also use the price form. Both controls update
the listing in the table. The guided run creates its own fixture.

Open **Support operations → Hand off a support conversation → Support Desk chat**.
Select a sample customer and describe a support issue. The page shows the
checked reply, any tools the agent used, and the saved revision. The agent
goes offline after eight seconds of idle time. Send a follow-up to load the
same ticket into a new process. Use **Request human support** to add the ticket
to the local queue and **Mark resolved** to remove it.

The desk uses the model in **Settings** for scope checks, replies, and output
checks. The model must support structured output and tool calls. The desk saves
approved exchanges and ticket status under `.jido_lab/support_desk`. Set
`JIDO_LAB_SUPPORT_DESK_STORE` to use a different Lab store. The guided run
reads these records without starting an agent. The Lab starts with its own
sample tickets. Saved tickets from an earlier agent namespace need an export
and import to appear under the renamed agent.

Open **Discord–Telegram bridge** to start a room with a resident Jido agent
and two local Chat endpoints. Send from either endpoint, inspect the agent
reply, and run checks for both routes and duplicate delivery. Stop the room
when you finish. The fixture uses the Jido and Jido Chat APIs with local
endpoints for Discord and Telegram.

For a **Runnable** entry, set the inputs in **Run** or **Guided checks**.
Select **Run scenario** to execute a single step. If the example has multiple
steps or provides commands, select **Start run**, then step through the
example or use **Run remaining steps** when available.
Use **Commands** to inspect state between steps when the scenario provides
them. Select an item in the run history to view earlier evidence.

The workbench keeps live sessions, guided runs, and open files when you switch
examples within the same browser session. Reloading starts a new session.
Source archives open their first file automatically. Select **Pin preview**
in **Source** to keep the selected file in view when you change tabs.

Open **Agent operations** to find the Turn Memory examples. **Restore the
context for a turn** compares full and filtered caller history. **Recover
work after an interruption** includes recovery of a committed reply after the
caller exits. Both examples use scripted inference in an isolated fixture store.

## Migrated spikes

The Lab uses the shared scenario code from these projects with its own dependency set.

| Project | Journey | Guided examples |
| --- | --- | --- |
| [Jarvis](../spikes/jarvis/shared) | Agent operations | Accept a complete Alice proposal and reject an incomplete one. |
| [Jido Work](../spikes/jido_work/shared) | Software delivery and operations, Workspace work | Repair the calculator through Jido Shell. Load the full Jido or Tutor skill and one reference. |
| [Jido Work System](../spikes/jido_work_system/shared) | Review and approval | Follow the failed review and choose to revise the note or end the run. |
| [Section 9](../spikes/section9/shared) | Review and approval | Check which actions the evaluator can propose. |

The complete Jido and Tutor skill files for these examples are in
[`priv/spike_skills/`](../priv/spike_skills).

## Find planned scenarios and source archives

A **Planned** entry shows the proposed inputs, steps, and expected evidence.
Choose **Planned** in the type filter to find outlines. You can also open
**Planned follow-ups** in the guide on a related runnable scenario.

Scenarios based on the Eve templates are grouped with the other scenarios
for the same task. Look for the source template in the guide or the **Outline** tab.

See the [standalone agent example backlog](../docs/plans/agent-example-backlog.md)
for ideas and pass conditions ranked from easy to hard.
See the [agent integration backlog](../docs/plans/agent-integration-backlog.md)
for standalone examples that combine Jido packages.

Open the **Source archives** journey or use the type filter to browse the original files
and checkout paths. Each archive links to its runnable V3 counterpart or a planned
port. The V3 entry links back to its archive. The archive page describes
coverage when a port demonstrates a smaller part of the original behavior.

## Add a runnable scenario

Follow the [scenario instructions](../lib/jido_lab/scenarios/AGENTS.md).
Use [`$lab-proof`](../.agents/skills/lab-proof/SKILL.md) when you need to prove
a new package integration.
Use [`$kata-lab-agent-design`](../.agents/skills/kata-lab-agent-design/SKILL.md)
to design or refine the agents in runnable scenarios.

1. Add an unnumbered folder under
   `lib/jido_lab/scenarios/<journey>/examples/<example>/`. Add a `README.md`,
   `scenario.ex`, the example inputs, and at least one `*_test.exs`.
   Put the shared agent and its business logic in the journey folder.
2. Use [`Jido.Lab.Scenario`](../lib/jido_lab/scenario.ex) in the entry module.
   Give `definition/0` a stable ID and a summary. Add fields, packages, a
   fixture label, or a `Jido.Lab.Web` LiveView as needed.
3. Add the ID to one use case in the [journey index](lib/jido_lab/journeys.exs).
   Use `primary_agent` and `sources:` to link the journey agent in **Source**.
   The first README heading supplies the title. The body supplies the guide, which appears on the **Run**
   tab for guided scenarios.
4. Use `setup/1`, `steps/0`, and optional commands and cleanup for the guided
   run. The workbench finds source in the folder. Use `sources:` for extra
   shared files outside it. An [evidence block](../lib/jido_lab/evidence.ex) can
   link to one of these files.
5. Assert the README's expected result in the default fixture test. Tag repeatable
   tests with `:lab_verification`. In the workbench, open **Test** and select
   **Run tests**. It runs those tests in a separate Mix process. The Lab
   checkout and Mix must be available to the web app.

```sh
mix test lib/jido_lab/scenarios/support/examples/telegram_case_lookup
mix test lib/jido_lab/scenarios/support/examples/telegram_case_lookup --only lab_verification
```

Use `mix test` for the full suite. Add `--include stress` or `--include live`
when you intend to run tests with those tags.

### Shared runtime and data

Use [`Jido.Lab.Runtime`](../lib/jido_lab/runtime.ex) to start normal scenario
agents. Use [`Jido.Lab.Inference`](../lib/jido_lab/inference.ex) for the active
model. Reuse the local Chat and Workspace helpers for compatible fixtures.
Keep Ash domains with their journeys and use ETS for repeatable local tests.
Turn Memory and Support Desk use dedicated Jido instances to demonstrate
different persistence and lifecycle behavior.

### Planned examples and source archives

For a planned example, use the same folder and index. Set
`use Jido.Lab.Scenario, status: :planned` in `scenario.ex`. Put the input,
steps, and expected evidence in the README. Set `follow_up_to` if it extends
a runnable scenario and `source_url` if it has a source template. Keep the ID
when you add the runtime callbacks and tests.

For an archived preview, add reviewed source under `priv/references/<id>/`
and register it in the [reference manifest](priv/references/index.json). Set
`successor` to the ID of the runnable or planned scenario.

The [runner](../lib/jido_lab/run.ex) is independent of Phoenix. Run `mix test`
to check the journeys, source previews, and starter scenarios on demand.
