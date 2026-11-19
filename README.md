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
The settings file contains the mode and model ID.

The listing chat sends the current title, price, and recent messages to the
selected model. Price changes use the form or a command such as
`set price to $25.00`. Choose **Offline commands** to use the example locally
without an inference request.

## Browse and run examples

Use the catalog sidebar to browse chapters and groups. The catalog shows
compact rows with up to 50 results per page. The URL retains the search
text, filters, and page number. Source previews use Lumis. Guides use MDEx.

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

For a **Runnable** entry, set the inputs in the sidebar and select **Start
run**. Select **Run next step** to advance one step. Use **Commands** to
inspect the current state between steps. The evidence panel shows the latest
output immediately. Open **Earlier results** to inspect previous steps and
commands. Use the file list to open a scrollable source preview beside the
controls. You can open or close a file during a run.

Runs start from the browser and belong to the current LiveView session. A
completed or stopped run keeps its evidence until you reload or change
scenarios. Source-only entries open the first file by default.

Open **Core → Durable turns** for the Turn Memory examples. One example compares
full and filtered caller history, shows the encoded size, and checks that both
histories give the model the same messages. The other exits a caller during
inference, recovers the committed reply with result handoff, and acknowledges
the reply. Both examples use scripted inference in an isolated fixture store.

| Chapter | Runnable examples |
| --- | --- |
| Agent integrations | Generate a report with an agent |
| AshJido | Update a listing, assign a Folio inbox item to a project |
| Chat | Chat with a durable support agent, validate a local delivery and reject an identity mismatch |
| Connect | Discover and inspect an MCP catalog tool |
| Core | Compare turn history, recover a committed reply, correlate a reply, fan out a signal, reject a turn, review a missing risk section |
| Marketplace | Increment a counter, adjust a demand score |
| Workspace | Compare a capture, refuse a read-only command, index Elixir source, coordinate through shared files |

A **Planned** entry shows the proposed inputs, steps, and expected evidence.
Choose **Planned** in the Type filter to browse these outlines.

A **Source only** entry shows selected original files and the checkout they
came from. Each archive links to its runnable V3 counterpart or a planned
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
2. Give the scenario a stable ID, chapter, group, title, and description.
   Define input defaults and optional choices. Use the optional `guide`
   field for Markdown.
3. Create a fixture in `setup/1`. Return ordered steps from `steps/0` and
   optional manual operations from `commands/0`. Each operation returns the
   next state and evidence, or an error.
4. To add interactive controls, set the optional `live_view` field to a
   LiveView module and include it in the scenario's source list. The page
   mounts it next to the guided run. Create fixtures only when the nested
   LiveView connects and release them when its process exits.
5. Release guided run resources in `close/1`. Reuse the
   [Workspace helpers](lib/jido_lab/workspace.ex) and
   [agent runtime helper](lib/jido_lab/agent_runtime.ex) when they fit.

For an archived preview, add reviewed source files under
`priv/references/<id>/` and add an entry to the
[reference manifest](priv/references/index.json). Set `successor` to the ID
of its runnable or planned V3 entry. Add planned outlines in
[`JidoLab.Plans`](lib/jido_lab/plans.ex). When you implement a plan, keep its
ID and remove its outline.

The [runner](lib/jido_lab/run.ex) is independent of Phoenix. Run `mix test`
to check the catalog, previews, and starter scenarios on demand.
