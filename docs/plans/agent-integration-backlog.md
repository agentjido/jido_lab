# Standalone agent integration backlog

Each example runs as its own Mix application with one Jido agent as its public
entry point. The application starts its own dependencies and can run without
the Lab web app. It can use a supervised worker when the example calls for
one. The numbers in the Source column refer to the ranks in the
[108-example backlog](agent-example-backlog.md).

## Package roles

| Package | Role in these examples |
| --- | --- |
| `jido` | Agent lifecycle, Signal routing, and workflow coordination. Every row uses it. |
| `ash_jido` | Expose Ash domain actions to Jido, store durable agent state when needed, or send Ash change events to Jido. Each row specifies the role it needs. |
| `jido_chat` | Receive and send conversation messages. Use the Chat SDK or plugin for one bot. Add Chat Runtime when the example needs managed rooms or history. |
| `jido_connect` | Read service data, handle service events, or call a scoped service action. Use the connector for the named service. |
| `jido_harness` | Run a coding CLI and collect progress and results. The host records the job and can start a replacement run after a BEAM restart. |
| `jido_realm` | Bind the agent to a file tree or a managed work environment. Use Memory for transient fixtures and a host-owned Local tree for files that must survive a process restart. |
| `jidoka_ui` | Show committed agent state in a LiveView surface. Send operator input back as a typed Signal. |

## 01 · Telegram file intake

The [runnable scenario](../../journey_old/lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/scenario.ex)
and its [integration tests](../../journey_old/lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/telegram_file_intake_test.exs) cover
agent restart and delivery replay. The Lab keeps this example separate from
the Discord–Telegram bridge, which checks message relay and duplicate delivery.

This example uses `jido`, `ash_jido`, `jido_chat`, and
`jido_realm`. A user sends a UTF-8 text attachment in Telegram. The agent uses
the provider attachment ID to download the bytes, saves the text in a
host-bound file Realm, and calls an AshJido Action to record the import. Ash
owns sender authorization for the import, the delivery key, and the import
status. The record stores the Realm-relative path and content digest. Use a
local Telegram transport fixture and a temporary Local Realm.

Use a stable delivery key scoped to the bot account and chat. Derive the
destination name from that key. If recovery finds a file at that path, check
its digest before it completes the existing import. Test the gap between
file creation and the Ash update. After restart and replay, there must be one
completed import and one file with the original bytes. An unauthorized sender
must produce zero files and zero import records. On a normal delivery, send a
receipt with the import ID. Record the provider message ID when available so a
replayed event can reuse the receipt.

The smallest next builds are **02** for UI, **03** for Connect, and **04** for
Harness. Each gives a small working example of one integration before the
later applications combine them.

## 1. One integration at a time

Package names in the tables use the short forms Ash, Chat, Connect, Harness,
Realm, and UI for the packages above.

| ID | Example | Packages beyond Jido | Source | Fixture and pass condition |
| --- | --- | --- | --- | --- |
| 02 | Ticket sorter | UI | 1, 10 | Sort six fixture tickets. The review surface shows the correct labels. A correction updates the committed agent revision. |
| 03 | GitHub issue digest | Connect | 52, 67 | Read a fixture GitHub issue list through the connector. The digest cites the expected issues. A connection without read scope makes zero provider calls. |
| 04 | Coding CLI task runner | Harness | 93 | A fake ACP provider emits progress and writes a small Markdown change in a temporary checkout. The final result names the changed file. A cancellation gives a cancelled result and stops the fixture process. |
| 05 | Durable goals coach | Ash | 45 | Save the agent checkpoint with Ash-backed persistence. Change the goal, restart the agent, and check that the next prompt uses the new target. |
| 06 | Local decision log | Realm | 3, 90 | Summarize three dated notes into a decision log. Run the same agent with Memory and Local bindings. Both produce the expected active decisions and citations. |
| 07 | Telegram FAQ bot | Chat | 9, 24, 28 | Route an addressed question through the Chat plugin. A fixture delivery and its replay produce one reply in the source chat. Unrelated chat messages produce zero replies. |

## 2. Combine two or three boundaries

| ID | Example | Packages beyond Jido | Source | Fixture and pass condition |
| --- | --- | --- | --- | --- |
| 08 | Telegram case lookup | Ash + Chat | 24, 47 | Use an Ash Action to read a case for the mapped sender. Both allowed and denied senders ask for the same case ID. Only the allowed sender receives case fields. |
| 09 | Telegram notes assistant | Chat + Realm | 3, 65 | Save a text note in a chat-specific file root. After the agent restarts, the same chat can find the note. A second chat cannot read it. |
| 10 | Gmail attachment index | Connect + Realm | 22, 65 | Fetch fixture Gmail attachments and save a local manifest. Replayed pages leave one file and one manifest entry for each supported attachment. |
| 11 | Web chat with history | Chat + UI | 49 | Render a managed Chat Runtime room in a UI surface. Reconnect after dropping a subscription. The surface shows all three messages in order, once each. |
| 12 | Invoice approval | Ash + UI | 48, 66 | Ash owns the invoice and approval policy. UI submits the reviewed revision. A valid approval creates one bill. A stale approval creates zero bills. |
| 13 | Support queue monitor | Connect + UI | 26, 63 | Read a fixture Zendesk queue and show ticket counts and the last successful refresh. A failed refresh gives a visible error and keeps the last successful counts. |
| 14 | Documentation patch worker | Harness + Realm | 4, 93 | The host binds a disposable fixture checkout for the Harness run. The fake ACP worker edits one Markdown file. The returned patch matches the Realm files and a sibling fixture checksum stays the same. |
| 15 | Coding session console | Harness + UI | 81, 93 | Show text, progress, and a permission request from an interactive Harness session. A reconnect restores the displayed event sequence. Denial reaches the provider and the requested write does not occur. |
| 16 | Calendar scheduling bot | Chat + Connect | 23, 68, 73 | Receive a Slack request and read three fixture Google calendars. Show a proposed slot in the same thread. Approval creates one fixture event after availability is checked again. |
| 17 | Issue opened from an Ash case | Ash + Connect | 62, 66 | An Ash notifier starts the agent when a case enters an eligible state. The GitHub fixture receives one issue. The case stores its issue ID after a duplicate delivery. |
| 18 | Reviewed Docs revision | Connect + Realm + UI | 25, 55, 89 | Load a fixture Google Docs revision, save the draft and diff in Realm, and approve it in UI. An upstream revision change blocks the stale write. The next approval saves one revision. |
| 19 | Support case with evidence | Ash + Chat + Realm | 24, 65, 83 | Extend 01 with a support status command and an evidence summary. The summary cites the stored file. The original chat gets the current case status. A second chat receives zero case details. |
| 20 | Scheduled release brief | Chat + Connect + Realm | 44, 52, 80 | Advance a test clock and read GitHub and Docs fixtures. Archive the cited brief in Realm and send it to one Slack thread. A replay produces one archive and one fixture post. |
| 21 | Cross-channel approval | Ash + Chat + UI | 68, 79 | Submit a request in Telegram and approve the same revision in UI with a linked identity. A second account cannot approve it. A valid replay leaves one approval record. |
| 22 | Recover a paused coding job | Ash + Harness + Realm | 59, 90, 98 | Store the approved job and an artifact reference in Ash. Stop the host after saving the first patch. Reopen the Realm on restart and finish with one accepted artifact. Check the result against the approved input revision. |

## 3. End-to-end examples

| ID | Example | Packages beyond Jido | Source | Fixture and pass condition |
| --- | --- | --- | --- | --- |
| 23 | Customer onboarding assistant | Ash + Chat + Connect + UI | 72, 74 | Read a fixture CRM order, write a draft checklist through Google Docs, and send the approved handoff to Slack. A changed order requires a new UI approval. |
| 24 | Fixture coding session from Slack | Chat + Connect + Harness + Realm + UI | 81, 93 | A Slack message names a fixture GitHub issue. The agent opens a disposable checkout, starts a fake ACP session, and shows revisions in UI. The reported diff and test result refer to the same commit. |
| 25 | Independent patch acceptance | Ash + Harness + Realm + UI | 108 | Grade two fixture patches to a report formatter in a separate checkout. Reject a patch that weakens an assertion and accept the implementation fix. Save both verdicts against the evaluated commits and show them in UI. |
| 26 | Documentation Software Factory | Ash + Chat + Connect + Harness + Realm + UI | Build first, 99, 108 | A fixture GitHub issue requests a documentation change. The agent asks for plan approval in UI, gives Harness a disposable Realm, checks the patch, and opens one fixture draft PR. Ash stores job and approval state. Slack receives the result. Replay after the patch is saved and verify that review, tests, and PR refer to the same commit. |

## Build and check each example

- Give each application a seed fixture, one documented run command, and an
  automated check for the pass condition. Use local provider fixtures and a
  fake ACP executable for repeatable runs. Add live provider runs only when
  they prove a specific transport or capability.
- Before building each application, compile its exact dependency set against
  one Jido v3 revision and record the resolved versions. Connect uses a v3
  development line. UI is experimental. Realm and Harness have their own host
  and runtime requirements. The combinations above are proposals.
- For a write, retry, or approval example, put a failure at the boundary it
  teaches. For example, replay the source event after the artifact write, or
  change the source revision after the operator opens the review page.
- For a Harness and Realm example, prove how the host gives the CLI access to
  the Realm checkout. Start with a host-local disposable path. Treat a remote
  Realm as a separate integration that must prove where the CLI runs and
  which files it can access.
