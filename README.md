# Jido Lab

Jido Lab is an internal Phoenix LiveView app for small, runnable Jido
examples. Use it to document workflows, inspect integrations, and reproduce
edge cases with controlled inputs.

## Start the lab

From the Jido workspace root, with Elixir 1.19 or later:

```sh
cd jido_lab
mix setup
mix phx.server
```

Open [Jido Lab](http://127.0.0.1:4000). To use a different port, start with
`PORT=4016 mix phx.server` and open port 4016 in the browser.

The app binds to loopback. Core, Chat, and Workspace use sibling checkouts.
Use a Chat V3 checkout with the current Core V3 checkout. Connect and AshJido
use pinned V3 Git revisions because their default branches still use V2.
The Lab overrides the transitive Core pin and keeps JSV at 0.28, which uses
IDNA 8. The lockfile records the resolved versions.

The current examples use local fixtures, including Ash ETS storage, a
local Chat adapter, and Connect catalog metadata.

## Set the default model

Open **Settings** in the Lab. Choose **LM Studio** and enter the model ID
shown by the local server, or choose **Hosted via ReqLLM** and enter a
`provider:model` ID. Select **Save settings**, then **Test saved model** to
send one short request. The Lab uses the saved model for the next chat
message that needs inference.

Put provider keys in `.env` beside `mix.exs`. See [the env example](.env.example)
for keys and optional model defaults. Restart Phoenix after editing `.env`.
Exported environment variables take precedence over `.env`. The saved model
takes precedence over the defaults in `.env` and persists across restarts.
The settings file contains the mode and model ID. Scenarios call
[`JidoLab.Inference.generate_text/2` or `stream_text/2`](lib/jido_lab/inference.ex)
with a prompt or chat messages and optional ReqLLM options. The Lab supplies
the active model and returns the ReqLLM response. An offline selection returns
`{:error, :offline}`.

```elixir
{:ok, response} = JidoLab.Inference.generate_text("Say hello", max_tokens: 60)
ReqLLM.Response.text(response)

{:ok, stream} = JidoLab.Inference.stream_text("Say hello")
Enum.each(ReqLLM.StreamResponse.tokens(stream), &IO.write/1)
```

The listing chat sends the current title, price, and recent messages to the
selected model. Price changes use the form or a command such as
`set price to $25.00`. Choose **Offline commands** to use the example locally
without an inference request.

## Browse and run examples

The dark workbench has three areas. Use the **Explorer** to browse by
chapter, group, or type. The selected example adds its packages and every
declared source file to the Explorer. Use the middle pane to run the example
or read its guide. The **Evidence** pane shows results, process details, or
check output. Open a source file beside the result, or select **Source** for
a full-width view. Evidence can link to a specific line.

The catalog shows runnable scenarios and standalone plans in compact rows,
with up to 50 results per page. The URL retains the search, filters, and page.

Use the **Interactive** type filter to find scenarios with their own LiveView.
In the Ash listing example, ask for the current price or send
`set price to $25.00`. You can also use the price form. Both controls update
the listing in the table. The guided run creates its own fixture.

Open **Chat → Durable agents → Support Desk chat** to use the support desk.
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
sample tickets.

Open **Discord–Telegram bridge** to start a room with a resident Jido agent
and two local Chat endpoints. Send from either endpoint, inspect the agent
reply, and run checks for both routes and duplicate delivery. Stop the room
when you finish. The fixture uses the Jido and Jido Chat APIs with local
endpoints for Discord and Telegram.

For a **Runnable** entry, set the inputs in **Run** or **Guided checks** and
select **Start run**. Step through the example or use **Run remaining steps**.
Use **Commands** to inspect state between steps when the scenario provides
them. Select an item in the run history to view earlier evidence.

The workbench keeps live sessions, guided runs, and open files when you switch
examples within the same browser session. Reloading starts a new session.
Source archives open their first file automatically.

Open **Core → Durable turns** for the Turn Memory examples. One example compares
full and filtered caller history, shows the encoded size, and checks that both
histories give the model the same messages. The other exits a caller during
inference, recovers the committed reply with result handoff, and acknowledges
the reply. Both examples use scripted inference in an isolated fixture store.

| Chapter | Runnable examples |
| --- | --- |
| AshJido | Update a listing, assign a Folio inbox item to a project |
| Chat | Chat with a durable support agent, validate a local delivery, relay chat between Discord and Telegram fixtures |
| Connect | Discover and inspect an MCP catalog tool |
| Core | Compare turn history, recover a committed reply, correlate a reply, fan out a signal, reject a turn, review a missing risk section |
| Marketplace | Adjust a demand score |
| Workspace | Compare a capture, refuse a read-only command, index Elixir source, coordinate through shared files, copy a file with a Jido agent, repair a calculator and verify it through Jido Shell |

## Migrated spikes

The Lab uses the shared scenario code from these projects with its own dependency set.

| Project | Lab catalog | Guided examples |
| --- | --- | --- |
| [Jarvis](spikes/jarvis/shared/) | Agents → Jarvis | Accept a complete Alice proposal and reject an incomplete one. |
| [Jido Work](spikes/jido_work/shared/) | Workspace → Jido Work | Repair the calculator through Jido Shell. Load the full Jido or Tutor skill and one reference. |
| [Jido Work System](spikes/jido_work_system/shared/) | Work systems → Jido Work System | Follow the failed review and choose to revise the note or end the run. |
| [Section 9](spikes/section9/shared/) | Work systems → Section 9 | Check which actions the evaluator can propose. |

The complete Jido and Tutor skill files for these examples are in
[`priv/spike_skills/`](priv/spike_skills/).

## Browse the catalog

A **Planned** entry shows the proposed inputs, steps, and expected evidence.
Choose **Planned** in the Type filter to browse standalone outlines. Open
**Planned follow-ups** under **Guide** on a runnable scenario to find its related outlines.

Choose **Source archives** in the Type filter to browse the original files
and checkout paths. Each archive links to its runnable V3 counterpart or a planned
port. The V3 entry links back to its archive. The archive page describes
coverage when a port demonstrates a smaller part of the original behavior.

## Add a runnable scenario

1. Add a module under [scenarios](lib/jido_lab/scenarios) in the
   `JidoLab.Scenarios` namespace. Add `use JidoLab.Scenario` to implement
   [the scenario behaviour](lib/jido_lab/scenario.ex) and enable source preview.
   Restart the development server after you add a scenario module so the
   catalog sees it. To show related files, pass paths relative to the
   scenario module, such as
   `use JidoLab.Scenario, sources: ["../workspace.ex"]`. Use distinct filenames.
2. Give the scenario a stable ID, chapter, group, title, description, and
   package list. Define input defaults and optional choices. Use `guide` for
   Markdown, `fixture` for a short environment label, and `check_note` to explain
   what the guided checks use.
3. Keep resource, adapter, and runtime code in files owned by the scenario.
   Include each file in `sources:`. Create the fixture in `setup/1`. Return
   ordered checks from `steps/0` and optional operations from `commands/0`.
   An operation can return label and value pairs, or a
   [`JidoLab.Evidence`](lib/jido_lab/evidence.ex) value. Set `source.file` to a
   declared filename and `source.focus` to text on the line to highlight.
4. Set `live_view` for interactive controls. Put its markup in a separate
   HEEx template and include both files in `sources:`. Use
   [`EvidenceView.block`](lib/jido_lab_web/components/evidence_view.ex) for the
   evidence pane. Create interactive resources only after the LiveView
   connects or when the user starts the fixture. Close them if its process exits.
5. Release guided run resources in `close/1`. In ExUnit, use `Run.start/2`
   and `Run.complete/1` to run the same checks as the browser. The catalog test
   runs the default configuration for every runnable entry.

For an archived preview, add reviewed source files under
`priv/references/<id>/` and add an entry to the
[reference manifest](priv/references/index.json). Set `successor` to the ID
of its runnable or planned V3 entry. Add planned outlines in
[`JidoLab.Plans`](lib/jido_lab/plans.ex). Set its parent scenario in
`@follow_up_to` when the plan extends an existing scenario. When you
implement a standalone plan, keep its ID and remove its outline.

The [runner](lib/jido_lab/run.ex) is independent of Phoenix. Run `mix test`
to check the catalog, previews, and starter scenarios on demand.
