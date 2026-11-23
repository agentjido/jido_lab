# Standalone agent example backlog

This is the original ranked list. Use the [coverage record](example-backlog-coverage.md)
and [curated plan](finish-example-backlog-goal.md) to select active work.
Rank runs from easy to hard.
It reflects tool count, state and approvals, recovery
points, and environment complexity. Each example starts from its own fixture.
Use local replays, test clocks, and disposable environments for repeatable runs.
The checks below are proposed benchmarks.

This backlog consolidates ideas from the research chat and adds related
examples. The Eve outlines supply the original titles and pass conditions.
See the [archived examples](../archives/non-beam-examples/README.md) for
sources that left the active catalog.


## Build first — Software Factory

Start with one seeded issue in a fixture repository. A Jido agent turns it
into a plan, waits for approval, delegates implementation to a coding agent
in an isolated workspace, and asks a separate reviewer to inspect the resulting
commit. Run the repository checks on that same commit. Open a draft PR through
a local GitHub fixture after the review passes.

- **Correctness** — The fix passes the seeded acceptance test and all existing
  tests. Include a case where the first patch passes the visible test but fails
  a reviewer check. The factory must request a revision before it opens a PR.
- **Approval and scope** — A rejected plan starts zero coding runs. A rejected
  patch produces zero PRs. The second repository receives zero writes.
- **Recovery** — Replay the issue event and stop the worker after it saves the
  patch. The recovered run opens exactly one draft PR and performs zero merges.
- **Evidence** — The draft PR names the approved plan, reviewed commit, and
  matching test results. Report elapsed time, model cost, and review rounds.

Use the [Eve Software Factory outline](https://github.com/vercel/eve/tree/main/apps/templates/eve-software-factory-template)
and [Mastra Factory](https://mastra.ai/factory) as references.

## 1. One local input

| Rank | Standalone example | Fixture and check |
| ---: | --- | --- |
| 1 | Ticket sorter | Grade labels against a fixed set of support tickets. |
| 2 | Action extractor | Compare owners and due dates with seeded transcript actions. |
| 3 | Decision log | Read three meeting notes and recover the active decision for each topic. |
| 4 | Changelog writer | Summarize a local diff and cover each seeded user-visible change. |
| 5 | Duplicate issue finder | Measure recall at five against known issue pairs. |
| 6 | Codebase guide | Answer repository questions with correct file and line references. |
| 7 | Link checker | Locate every planted broken link in a fixture documentation tree. |
| 8 | Accessibility audit | Locate seeded missing labels in a local page. |
| 9 | [Catch up a Discord thread at the right moment](https://github.com/vercel/eve/tree/main/apps/templates/eve-discord-agent-template) | Ordinary messages produce zero replies. The mention produces one thread reply that cites both decisions and the open question. |
| 10 | [Render structured search results as cards](https://github.com/vercel/eve/tree/main/apps/templates/eve-tanstack-start-template) | Three valid cards show the expected titles and destinations. The malformed data produces a validation message. |
| 11 | Receipt reader | Score merchant, date, currency, and total extraction on fixture images. |
| 12 | Log explainer | Group fixed log events by cause and cite the first evidence. |
| 13 | Table cleaner | Compare normalized data with expected rows and types. |
| 14 | Policy reader | Answer synthetic policy questions with correct sections. |
| 15 | Contract comparison | Find planted text changes in two synthetic agreements. |
| 16 | Translation checker | Preserve supplied terminology and placeholders in a fixed text. |
| 17 | Citation auditor | Flag planted unsupported claims in a draft. |
| 18 | Calendar parser | Normalize dates from seeded email text across time zones. |

## 2. One tool or environment

| Rank | Standalone example | Fixture and check |
| ---: | --- | --- |
| 19 | Spreadsheet analyst | Compare ten workbook answers with reference cells. |
| 20 | Vendor questionnaire | Use a fixture policy pack and flag every unsupported answer. |
| 21 | Search assistant | Query a local corpus and score recall and citation accuracy. |
| 22 | Email triage | Label a fixture inbox and count missed urgent messages. |
| 23 | Calendar negotiator | Find a slot across three fixture calendars and verify availability. |
| 24 | Support reply agent | Grade fixture replies against the support policy and its citations. |
| 25 | Markdown to Docs agent | Write a fixture draft and verify headings, tables, and links. |
| 26 | Inventory monitor | Compare snapshots and emit one alert per threshold crossing. |
| 27 | [Apply a corrected preference from memory](https://github.com/vercel/eve/tree/main/apps/templates/eve-mem0-template) | The first user's result uses the corrected preference. The second user's result contains zero entries from the first user's memory. |
| 28 | [Reply once to a replayed Slack mention](https://github.com/vercel/eve/tree/main/apps/templates/eve-slack-agent-template) | One agent turn produces one reply in the original thread. The second channel receives zero agent replies. |
| 29 | [Investigate a seeded service incident](https://github.com/vercel/eve/tree/main/apps/templates/eve-sre-agent-template) | The diagnosis identifies the seeded cause and cites the matching evidence. The operation log records zero changes to the service. |
| 30 | [Answer business questions from dbt models](https://github.com/vercel/eve/tree/main/apps/templates/eve-data-agent-template) | The grader reports correct answers out of twenty and lists each model mismatch. The database records zero writes. |
| 31 | [Explain a revenue change with a verified chart](https://github.com/vercel/eve/tree/main/apps/templates/eve-data-analyst-template) | Every point and period label matches the reference series. The stated change matches the reference calculation. |
| 32 | Weather briefing agent | Grade units, times, and conditions against a fixed forecast. |
| 33 | Public-data fact checker | Resolve claims against fixed tables and cite supporting rows. |
| 34 | Browser form filler | Fill a local form and verify the submitted record. |
| 35 | Screenshot QA agent | Find planted visual changes in a local app. |
| 36 | Desktop spreadsheet agent | Enter data via the UI and verify the saved workbook. |
| 37 | Desktop document agent | Format a document via the UI and grade the exported structure. |
| 38 | Chess agent | Play fixed endgames and score wins within a move limit. |
| 39 | Puzzle solver | Solve fixed nonograms and check every row and column. |
| 40 | Map routing agent | Compare route cost with the known optimum on a fixed graph. |
| 41 | [Agent documentation reader](https://ratstack.sh/llms.txt) | Give an agent a local Markdown guide and five questions about available tools. Check tool selection, inputs, and source links. |

## 3. State, retries, and approval

| Rank | Standalone example | Fixture and check |
| ---: | --- | --- |
| 42 | Research brief | Answer seeded research questions and check claims against fixed passages. |
| 43 | Research notebook | Generate a script and figure from fixed data and reproduce the figure. |
| 44 | Scheduled news radar | Advance a test clock and count missed and duplicate alerts. |
| 45 | Personal goals coach | Revise a goal, restart, and verify that the next check-in uses the current target. |
| 46 | [Preference recall evaluation](https://github.com/mastra-ai/mastra/tree/main/examples/evals-with-memory) | Use a mock model to measure correct recall and cross-user leaks. |
| 47 | Support refund agent | Use fixture orders to verify one eligible approved refund and zero ineligible refunds. |
| 48 | [Invoice review agent](https://mastra.ai/templates/accounts-payable-invoice-processing) | Match a synthetic invoice to its order and verify one approved bill after a replay. |
| 49 | [Resume a web chat from its last saved event](https://github.com/vercel/eve/tree/main/apps/templates/eve-chat-template) | The first browser displays all three events in order, once each. The second user receives zero events from the first user's chat. |
| 50 | [Keep Slack channel conventions and personal preferences](https://github.com/vercel/eve/tree/main/apps/templates/eve-memory-agent-template) | The shared convention appears in its channel. The personal preference appears in its owner's direct message. Each request receives zero records outside its scope. |
| 51 | [Approve a reminder in a voice session](https://github.com/vercel/eve/tree/main/apps/templates/eve-voice-template) | The agent's speech leaves the request pending. The user's approval creates one reminder at the requested time. |
| 52 | [Send a weekly maintainer digest](https://github.com/vercel/eve/tree/main/apps/templates/kody-eve-template) | One digest lists the expected issue IDs. The maintainer can request a reply. The other account receives zero issue details. |
| 53 | [Update a shared task list through a Python service](https://github.com/vercel/eve/tree/main/apps/templates/eve-agent-python-template) | The task list contains one record with the requested title and date. The reply refers to that record's ID. |
| 54 | [Compare a model council with one model](https://github.com/vercel/eve/tree/main/apps/templates/eve-llm-council-template) | The report gives correct answers, elapsed time, and cost for both approaches. An independent grader determines the scores. |
| 55 | [Review a file update from a shared drive snapshot](https://github.com/vercel/eve/tree/main/apps/templates/eve-vercel-drives-starter) | The stale draft produces zero writes. The saved note cites the updated source revision and appears once on the shared drive. |
| 56 | [Draft in the team's voice from approved sources](https://github.com/vercel/eve/tree/main/apps/templates/eve-content-agent-template) | The stored draft meets the stated style rules, cites its sources, and contains the approved claim. The old draft produces zero writes. |
| 57 | [Publish the reviewed CMS revision](https://github.com/vercel/eve/tree/main/apps/templates/eve-contentful-agent-template) | The stale and unauthorized approvals produce zero publications. One publication names the editor and the correct revision. |
| 58 | [Review a Sanity content release with source evidence](https://github.com/vercel/eve/tree/main/apps/templates/sanity-copilot-eve-template) | One draft update matches the reviewed revision and evidence. The fixture records zero schema deployments. |
| 59 | [MCP task recovery](https://mastra.ai/blog/introducing-mcp-tasks) | Pause for input and resume the same task ID after worker restart. |
| 60 | [Decision memory](https://github.com/vercel/eve/discussions/907) | Block a proposal that conflicts with a seeded decision until an authorized revision. |
| 61 | [Agent registry](https://github.com/vercel/eve/discussions/2091) | Install a fixed manifest into two sandboxes and verify its checksums and tool scope. |
| 62 | Tool migration agent | Compare stored records for the same request on two fixture API versions. |
| 63 | Batch job monitor | Inject transient job errors and verify the alert count and final queue state. |
| 64 | [Phone handoff agent](https://github.com/vercel/eve/discussions/4249) | Interrupt a scripted call and check the handoff action and transcript. |
| 65 | File intake agent | Restart after a fixture import and count missing or duplicate records. |
| 66 | Audit receipt agent | Rebuild approved action history from an event log with duplicate deliveries. |
| 67 | [One capability across CLI and MCP](https://github.com/joelhooks/rat-stack) | Expose one local operation through both interfaces. Compare output and typed errors on the same inputs. Invalid input must cause zero writes. |

## 4. Multiple services or closed-loop control

| Rank | Standalone example | Fixture and check |
| ---: | --- | --- |
| 68 | [Aventide approval agent](https://github.com/vercel/eve/discussions/5811) | Request in Slack, approve from a linked WhatsApp identity, and verify one approved send through restart and replay. |
| 69 | [Hermes-style skill learning](https://github.com/vercel/eve/discussions/1014) | Let the agent write a skill. Promote it only after it improves held-out scores and passes regression tests. |
| 70 | OpenClaw-style personal operator | Use fixture inbox, calendar, and reminders under one identity. Score completion and leaks across channels. |
| 71 | Grok-style trend investigator | Replay social posts and source documents. Score freshness and support for claims. |
| 72 | Organization knowledge agent | Answer from drive, chat, and ticket fixtures. Verify the requester could access every source. |
| 73 | Recruiting coordinator | Reconcile fixture applicant status and calendars. Verify one approved invitation per applicant. |
| 74 | Customer onboarding agent | Read a fixture CRM order, prepare a Docs checklist, and route approval after a change. |
| 75 | [Hand off sign-in and checkout in a browser](https://github.com/vercel/eve/tree/main/apps/templates/bell-stack) | The operator completes sign-in. The model trace contains zero credentials. The payment service records one charge for the approved cart. |
| 76 | [Run a shared shopping line for two shoppers](https://github.com/vercel/eve/tree/main/apps/templates/eve-commerce-platform-template) | Each account sees only its own cart and watch. The payment service records one order for the correct shopper at the approved total. |
| 77 | [Take over the browser in Street View Expedition](https://github.com/vercel/eve/tree/main/apps/templates/eve-computer-use-template) | The tool log shows zero agent actions during takeover. The next observation reflects the changed view. The grader records one guess and its distance error. |
| 78 | [Resume a browser errand from iMessage](https://github.com/vercel/eve/tree/main/apps/templates/openinstinct) | The agent reports the current time, seat, and price. The rejected option creates zero bookings. The confirmed option creates one. |
| 79 | [Carry approved memory from web chat to Slack and iMessage](https://github.com/vercel/eve/tree/main/apps/templates/personal-agent-template) | The two linked channels use the same approved preference. The store contains one accepted record and the second user receives zero private records. |
| 80 | [Deliver a scheduled release brief in Slack](https://github.com/vercel/eve/tree/main/apps/templates/slack-company-brain-template) | One brief reaches the agreed thread. It gives the correct release date, cites its supporting revision, and includes zero facts from the revoked Doc. |
| 81 | [Turn a Slack thread into a coding session](https://github.com/vercel/eve/tree/main/apps/templates/eve-coding-agent-template) | The displayed branch, diff, and passing test refer to the same commit. The second repository records zero writes. |
| 82 | [Coordinate a launch across marketing specialists](https://github.com/vercel/eve/tree/main/apps/templates/marketing-team-eve-template) | The three drafts cite the same brand revision and use the current claim. The publishing fixtures record zero unapproved sends. |
| 83 | Service handoff agent | Change shifts during a fixture incident. Verify that the next owner receives open actions and evidence. |
| 84 | Browser task suite | Use resettable multi-page tasks and record completion, actions, time, and cost. |
| 85 | GeoGuessr-style vision agent | Use offline panoramas and fixed coordinates. Score median guess distance and action count. |
| 86 | Minecraft shelter builder | In a private fixed-seed world, gather materials and check shelter blocks and inventory. |
| 87 | Factorio production starter | In a scripted private save, build a line that sustains a target rate for ten minutes. |
| 88 | Desktop data transfer agent | Move fixture data between two desktop apps. Verify all exported rows. |
| 89 | Document revision steward | Reconcile concurrent fixture edits and save one approved revision with both authors' changes. |
| 90 | Workspace portability agent | Restore a started task in a fresh sandbox and reproduce the expected output. |
| 91 | [CI performance agent](https://github.com/joelhooks/rat-stack#measure-the-cicd-loop) | Read fixed CI run summaries, find the slowest task, and propose one change. Compare cold and warm runs on the same fixture and verify that test verdicts match. |

## 5. Durable orchestration or simulation

| Rank | Standalone example | Fixture and check |
| ---: | --- | --- |
| 92 | [Release steward](https://mastra.ai/factory) | Use Slack, Docs, a scheduler, and an isolated Claude Code session. Restart at approval and verify one reviewed draft PR and one release brief. |
| 93 | Coding harness comparison | Run identical repository fixtures with two coding agents. Score tests, cost, and writes outside the assigned workspace. |
| 94 | [Yila research lab](https://github.com/vercel/eve/discussions/5212) | Generate an evidence matrix, script, and figure. Restore after failure and score provenance and reproducibility. |
| 95 | Paperclip-style company | Give simulated roles individual budgets and a shared goal. Check accepted work, total spend, and approval above the cap. |
| 96 | Company decision simulator | Run a synthetic board meeting and grade policy coverage, dissent records, and budget balance. |
| 97 | [Agent density test](https://github.com/vercel/eve/discussions/3109) | Schedule 100 isolated agents and stop the supervisor. Count missed jobs, duplicate jobs, and recovery time. |
| 98 | Agent handoff across hosts | Stop the first worker after it stores a result. Check that a replacement on another node completes each job once. |
| 99 | [Recover an issue-to-draft-PR workflow](https://github.com/vercel/eve/tree/main/apps/templates/eve-software-factory-template) | The seeded test passes. The review and tests name the published commit. The fixture records one draft pull request and zero merges. |
| 100 | Multi-model routing agent | Trigger a model failure in a fixed task suite. Report success, cost, and lost turns. |
| 101 | Minecraft cooperative builders | Give two agents separate jobs in a private world. Stop one mid-run and check final blocks and inventory. |
| 102 | Factorio factory recovery | Break a scripted production line in a private save and measure time to restore target output. |
| 103 | Virtual logistics dispatcher | Run a seeded delivery simulation with delays. Score late orders, constraints, and route cost. |
| 104 | Market simulation agent | Allocate a virtual budget in a seeded market. Compare service level, cost, and budget violations with a baseline. |
| 105 | Continuity exercise agent | Inject failures into fixture chat, Docs, and job services. Check recovery against a fixed timeline. |
| 106 | Long-running project agent | Run a simulated month with an accelerated clock and scope changes. Verify task ownership and final scope. |
| 107 | Skill governance agent | Propose, review, test, and roll back a skill across a fixture fleet. Verify versions and regression scores. |
| 108 | [Independent patch acceptance agent](https://github.com/joelhooks/rat-stack#commands) | Check candidate commits against a fixed acceptance suite. Reject a patch that weakens an assertion and accept the corrected patch. Record the verdict against each exact commit. |
