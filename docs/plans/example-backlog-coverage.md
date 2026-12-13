# Jido Lab backlog coverage

Started 2026-11-22. A row is complete when its linked proof tests its contract.
Track package problems in the [sharp-edge backlog](jido-sharp-edge-backlog.md).
The [curated plan](finish-example-backlog-goal.md) defines the active scope.
Checks for retired ranks record historical results. Git commit `4573dbd`
preserves their source and tests under `docs/archives/non-beam-examples/`.

## Integration entries

From the [integration backlog](agent-integration-backlog.md).

| ID | Idea | Coverage |
| --- | --- | --- |
| I01 | Telegram file intake | [Verified · telegram-file-intake](#telegram-file-intake) |
| I02 | Ticket sorter | [Verified · ticket-sorter](#ticket-sorter) |
| I03 | GitHub issue digest | [Verified · github-issue-digest](#github-issue-digest) |
| I04 | Coding CLI task runner | [Verified · coding-cli-task-runner](#coding-cli-task-runner) |
| I05 | Durable goals coach | [Verified · durable-goals-coach](#durable-goals-coach) |
| I06 | Local decision log | [Verified · local-decision-log](#local-decision-log) |
| I07 | Telegram FAQ bot | [Verified · telegram-faq-bot](#telegram-faq-bot) |
| I08 | Telegram case lookup | [Verified · telegram-case-lookup](#telegram-case-lookup) |
| I09 | Telegram notes assistant | [Verified · telegram-notes-assistant](#telegram-notes-assistant) |
| I10 | Gmail attachment index | [Verified · gmail-attachment-index](#gmail-attachment-index) |
| I11 | Web chat with history | [Verified · web-chat-history](#web-chat-with-history) |
| I12 | Invoice approval | [Verified · invoice-approval](#invoice-approval) |
| I13 | Support queue monitor | [Verified · support-queue-monitor](#support-queue-monitor) |
| I14 | Documentation patch worker | [Covered · coding-cli-task-runner](#documentation-patch-worker) |
| I15 | Coding session console | [Verified · coding-session-console](#coding-session-console) |
| I16 | Calendar scheduling bot | [Verified · calendar-scheduling-bot](#calendar-scheduling-bot) |
| I17 | Issue opened from an Ash case | [Verified · ash-case-issue](#ash-case-issue) |
| I18 | Reviewed Docs revision | [Verified · connect-review-write](#reviewed-docs-revision) |
| I19 | Support case with evidence | [Covered · telegram-file-intake](#support-case-with-evidence) |
| I20 | Scheduled release brief | [Verified · slack-company-brain-template](#scheduled-release-brief) |
| I21 | Cross-channel approval | [Covered · invoice-approval](#cross-channel-approval) |
| I22 | Recover a paused coding job | [Verified · recover-coding-job](#recover-a-paused-coding-job) |
| I23 | Customer onboarding assistant | [Verified · customer-onboarding-assistant](#customer-onboarding-assistant) |
| I24 | Fixture coding session from Slack | [Verified · eve-coding-agent-template](#fixture-slack-coding-session) |
| I25 | Independent patch acceptance | [Verified · independent-patch-acceptance](#independent-patch-acceptance) |
| I26 | Documentation Software Factory | [Verified · eve-software-factory-template](#documentation-software-factory) |

## Original ranks

From the [original backlog](agent-example-backlog.md).

| ID | Idea | Coverage |
| --- | --- | --- |
| R001 | Ticket sorter | [Covered · ticket-sorter](#ticket-sorter) |
| R002 | Action extractor | [Covered · local-decision-log](#meeting-follow-up) |
| R003 | Decision log | [Covered · local-decision-log](#local-decision-log) |
| R004 | Changelog writer | [Covered · workspace-repository-investigation](#repository-investigation) |
| R005 | Duplicate issue finder | [Verified · duplicate-issue-finder](#duplicate-issue-finder) |
| R006 | Codebase guide | [Verified · workspace-repository-investigation](#repository-investigation) |
| R007 | Link checker | [Verified · documentation-checks](#documentation-checks) |
| R008 | Accessibility audit | [Covered · documentation-checks](#documentation-checks) |
| R009 | Catch up a Discord thread at the right moment | [Verified · eve-discord-agent-template](#discord-thread-recap) |
| R010 | Render structured search results as cards | [Verified · eve-tanstack-start-template](#structured-search-cards) |
| R011 | Receipt reader | [Verified · receipt-reader](#receipt-reader) |
| R012 | Log explainer | [Covered · eve-sre-agent-template](#service-incident) |
| R013 | Table cleaner | [Verified · office-imports](#office-imports) |
| R014 | Policy reader | [Verified · policy-evidence](#policy-evidence) |
| R015 | Contract comparison | [Verified · text-change-review](#text-change-review) |
| R016 | Translation checker | [Covered · text-change-review](#text-change-review) |
| R017 | Citation auditor | [Covered · policy-evidence](#policy-evidence) |
| R018 | Calendar parser | [Covered · office-imports](#office-imports) |
| R019 | Spreadsheet analyst | [Verified · spreadsheet-analyst](#spreadsheet-analyst) |
| R020 | Vendor questionnaire | [Covered · policy-evidence](#policy-evidence) |
| R021 | Search assistant | [Covered · workspace-repository-investigation](#repository-guide-search) |
| R022 | Email triage | [Verified · email-triage](#email-triage) |
| R023 | Calendar negotiator | [Covered · calendar-scheduling-bot](#calendar-scheduling-bot) |
| R024 | Support reply agent | [Covered · policy-evidence](#policy-evidence) |
| R025 | Markdown to Docs agent | [Blocked · Docs batch request encoding](#docs-batch-request-encoding) |
| R026 | Inventory monitor | [Verified · inventory-monitor](#inventory-monitor) |
| R027 | Apply a corrected preference from memory | [Blocked · Mem0 package compatibility](#mem0-package-compatibility) |
| R028 | Reply once to a replayed Slack mention | [Verified · eve-slack-agent-template](#slack-mention-replay) |
| R029 | Investigate a seeded service incident | [Verified · eve-sre-agent-template](#service-incident) |
| R030 | Answer business questions from dbt models | Retired · [dbt business questions](#dbt-business-questions) |
| R031 | Explain a revenue change with a verified chart | Retired · [Verified revenue chart](#verified-revenue-chart) |
| R032 | Weather briefing agent | [Verified · weather-briefing](#weather-briefing) |
| R033 | Public-data fact checker | [Covered · policy-evidence](#policy-evidence) |
| R034 | Browser form filler | Retired · [Browser form and screenshot QA](#browser-form-and-screenshot-qa) |
| R035 | Screenshot QA agent | Retired · [Browser form and screenshot QA](#browser-form-and-screenshot-qa) |
| R036 | Desktop spreadsheet agent | Retired · [Desktop office exports](#desktop-office-exports) |
| R037 | Desktop document agent | Retired · [Desktop office exports](#desktop-office-exports) |
| R038 | Chess agent | Retired · [Chess endgames](#chess-endgames) |
| R039 | Puzzle solver | Verified · [Nonogram solver](#nonogram-solver) |
| R040 | Map routing agent | Verified · [Map routing](#map-routing) |
| R041 | Agent documentation reader | Verified · [Agent documentation reader](#agent-documentation-reader) |
| R042 | Research brief | Retired · [Research brief and notebook](#research-brief-and-notebook) |
| R043 | Research notebook | Retired · [Research brief and notebook](#research-brief-and-notebook) |
| R044 | Scheduled news radar | [Covered · slack-company-brain-template](#scheduled-release-brief) |
| R045 | Personal goals coach | [Covered · durable-goals-coach](#durable-goals-coach) |
| R046 | Preference recall evaluation | [Covered · eve-memory-agent-template](#slack-preference-recall) |
| R047 | Support refund agent | [Covered · eve-commerce-platform-template](#shared-shopping-line-and-support-refund) |
| R048 | Invoice review agent | [Covered · invoice-approval](#invoice-approval) |
| R049 | Resume a web chat from its last saved event | [Covered · web-chat-history](#web-chat-with-history) |
| R050 | Keep Slack channel conventions and personal preferences | [Verified · eve-memory-agent-template](#slack-preference-recall) |
| R051 | Approve a reminder in a voice session | [Verified · eve-voice-template](#voice-reminder-approval) |
| R052 | Send a weekly maintainer digest | [Verified · kody-eve-template](#weekly-maintainer-digest) |
| R053 | Update a shared task list through a Python service | Retired · [Python task service](#python-task-service) |
| R054 | Compare a model council with one model | [Verified · eve-llm-council-template](#model-council-benchmark) |
| R055 | Review a file update from a shared drive snapshot | [Verified · eve-vercel-drives-starter](#shared-drive-snapshot-review) |
| R056 | Draft in the team's voice from approved sources | [Verified · eve-content-agent-template](#approved-release-notes) |
| R057 | Publish the reviewed CMS revision | [Verified · eve-contentful-agent-template](#reviewed-cms-publication) |
| R058 | Review a Sanity content release with source evidence | [Verified · sanity-copilot-eve-template](#sanity-release-review) |
| R059 | MCP task recovery | [Verified · mcp-task-recovery](#mcp-task-recovery) |
| R060 | Decision memory | [Covered · local-decision-log](#authorized-decision-memory) |
| R061 | Agent registry | [Verified · agent-registry](#agent-registry-installation) |
| R062 | Tool migration agent | [Verified · connect-schema-drift](#mcp-tool-migration) |
| R063 | Batch job monitor | [Verified · v3-job-recovery](#batch-job-monitor) |
| R064 | Phone handoff agent | [Verified · phone-handoff](#interrupted-phone-handoff) |
| R065 | File intake agent | [Covered · telegram-file-intake](#telegram-file-intake) |
| R066 | Audit receipt agent | [Verified · audit-receipts](#audit-receipt-rebuild) |
| R067 | One capability across CLI and MCP | Pending |
| R068 | Aventide approval agent | Pending |
| R069 | Hermes-style skill learning | Pending |
| R070 | OpenClaw-style personal operator | Pending |
| R071 | Grok-style trend investigator | Pending |
| R072 | Organization knowledge agent | Pending |
| R073 | Recruiting coordinator | Pending |
| R074 | Customer onboarding agent | [Covered · customer-onboarding-assistant](#customer-onboarding-assistant) |
| R075 | Hand off sign-in and checkout in a browser | Retired · Browser sign-in and checkout |
| R076 | Run a shared shopping line for two shoppers | [Verified · eve-commerce-platform-template](#shared-shopping-line-and-support-refund) |
| R077 | Take over the browser in Street View Expedition | Retired · Street View browser takeover |
| R078 | Resume a browser errand from iMessage | Retired · Browser errands |
| R079 | Carry approved memory from web chat to Slack and iMessage | Pending |
| R080 | Deliver a scheduled release brief in Slack | [Covered · slack-company-brain-template](#scheduled-release-brief) |
| R081 | Turn a Slack thread into a coding session | [Covered · eve-coding-agent-template](#fixture-slack-coding-session) |
| R082 | Coordinate a launch across marketing specialists | Pending |
| R083 | Service handoff agent | Pending |
| R084 | Browser task suite | Retired · Browser automation |
| R085 | GeoGuessr-style vision agent | Retired · Panorama guessing |
| R086 | Minecraft shelter builder | Retired · Minecraft runtime |
| R087 | Factorio production starter | Retired · Factorio runtime |
| R088 | Desktop data transfer agent | Retired · Desktop applications |
| R089 | Document revision steward | [Covered · connect-review-write](#reviewed-docs-revision) |
| R090 | Workspace portability agent | Pending |
| R091 | CI performance agent | Pending |
| R092 | Release steward | Pending |
| R093 | Coding harness comparison | Pending |
| R094 | Yila research lab | Pending |
| R095 | Paperclip-style company | Pending |
| R096 | Company decision simulator | Pending |
| R097 | Agent density test | Pending |
| R098 | Agent handoff across hosts | Pending |
| R099 | Recover an issue-to-draft-PR workflow | [Covered · eve-software-factory-template](#documentation-software-factory) |
| R100 | Multi-model routing agent | Pending |
| R101 | Minecraft cooperative builders | Retired · Minecraft runtime |
| R102 | Factorio factory recovery | Retired · Factorio runtime |
| R103 | Virtual logistics dispatcher | Pending |
| R104 | Market simulation agent | Pending |
| R105 | Continuity exercise agent | Pending |
| R106 | Long-running project agent | Pending |
| R107 | Skill governance agent | Pending |
| R108 | Independent patch acceptance agent | [Covered · independent-patch-acceptance](#independent-patch-acceptance) |

## Proof evidence

The Lab resolves Jido at `e2c424df`, Chat at `6134155b`, Realm at
`1650ae2e`, and Connect at `f10cf305` from the workspace. Local paths
also include the working tree at test time. Tests before the GitHub digest
used Connect at `c8be6972`. At that time, the [Mix lock](../../mix.lock) recorded
AshJido at `ae6ebdfa`, Harness at `d4414bb4`, UI at `6cce8e7f`,
Ash at `3.37.7`, and Simple SAT at `0.1.4`. The Lab now uses Jidoka UI at `9b683654`.

### Telegram file intake

- **Items** — I01 and R065.
- **Scenario** — [telegram-file-intake](../../journey_old/lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/README.md).
- **Check** — `MIX_OS_CONCURRENCY_LOCK=0 mix test lib/jido_lab/scenarios/document_work/examples/telegram_file_intake test/jido_lab_web/catalog_workbench_test.exs` passed all 11 tests.
- **Evidence** — A replacement agent completes the same pending record and leaves
  one file with the original bytes. Replay returns the stored receipt. Unauthorized
  senders and digest mismatches fail.
- **Model** — Scripted evidence reviewer. ExUnit verifies the record, file, and
  transport effects independently.
- **Catalog decision** — Keep. The bridge scenario checks message relay and
  duplicate delivery. This proof checks file and record recovery.
- **Sharp edges** — LAB-EDGE-001 and LAB-EDGE-002.

### Ticket sorter

- **Items** — I02 and R001.
- **Scenario** — [ticket-sorter](../../journey_old/lib/jido_lab/scenarios/support/examples/ticket_sorter/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/support/examples/ticket_sorter lib/jido_lab/scenarios/workspace_work/examples/local_decision_log lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner test/jido_lab_web/catalog_workbench_test.exs` passed all 11 tests.
- **Evidence** — Jido UI renders six expected labels from agent state. A
  routed correction advances the committed revision and changes only ticket
  6. An interaction for the previous revision fails.
- **Model** — Scripted evidence reviewer. ExUnit checks the labels and revision.
- **Catalog decision** — Keep. This proof covers a Jido UI action and stale
  revision, which the support-chat LiveView does not use.
- **Sharp edge** — LAB-EDGE-003.

### Coding CLI task runner

- **Item** — I04.
- **Scenario** — [coding-cli-task-runner](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner/README.md).
- **Check** — The 11-test command under Ticket sorter includes this scenario
  and the catalog.
- **Evidence** — The real Harness adapter reads events from a local ACP
  process. One run changes and names the README. The second emits one
  cancellation result, stops its process, and leaves its README intact.
- **Model** — Scripted ACP provider and scripted evidence reviewer.
- **Catalog decision** — Keep. This is the detached run and cancellation proof.
  R093 still requires a comparison of two providers on identical inputs.
- **Sharp edge** — LAB-EDGE-005.

### Local decision log

- **Items** — I06 and R003.
- **Scenario** — [local-decision-log](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/local_decision_log/README.md).
- **Check** — The 11-test command under Ticket sorter includes this scenario
  and the catalog.
- **Evidence** — The same agent uses the Memory and Local Realm contracts
  to read three notes and write matching decisions with citations. A malformed
  note fails on both backends.
- **Model** — Scripted evidence reviewer. ExUnit checks the exact file text
  and malformed-input error.
- **Catalog decision** — Keep. Agent Copy covers file routing. This proof
  covers the same route and content across two backends.

### Durable goals coach

- **Items** — I05 and R045.
- **Scenario** — [durable-goals-coach](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/durable_goals_coach/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/durable_goals_coach` passed both tests.
- **Evidence** — Jido uses Ash-backed persistence to restore a revised goal
  into a replacement agent. The first check-in uses the updated goal.
  A rejected blank update leaves the original value in the restored state.
- **Model** — Scripted evidence reviewer. ExUnit checks both prompts and the
  restore. The Ash ETS fixture covers agent restart within the BEAM.
- **Catalog decision** — Keep. Turn Memory uses Jido ETS and focuses on
  retained replies. This proof uses the AshJido store and a saved goal.

### Telegram FAQ bot

- **Item** — I07.
- **Scenario** — [telegram-faq-bot](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_faq_bot/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/support/examples/telegram_faq_bot`
  passed both tests. The subsequent full Lab suite passed all 75 tests.
- **Evidence** — The Telegram adapter and Chat plugin route an addressed
  question, send one reply to its source message, and return a completion
  signal. Replay and unrelated input produce no reply. The connection
  rejects a message from a second room.
- **Model** — Scripted evidence reviewer. ExUnit checks the transport and
  agent state.
- **Catalog decision** — Keep. Chat Delivery checks delivery normalization.
  This proof checks a Telegram provider reply through the Chat plugin.

### Telegram case lookup

- **Item** — I08.
- **Scenario** — [telegram-case-lookup](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_case_lookup/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/support/examples/telegram_case_lookup lib/jido_lab/scenarios/team_communication/examples/telegram_notes_assistant test/jido_lab_web/catalog_workbench_test.exs` passed all 10 tests.
- **Evidence** — A generated AshJido read Action applies the mapped sender
  as the Ash actor. Only the owner gets the subject and status. The other
  sender gets a generic reply in a separate chat.
- **Model** — Scripted evidence reviewer. ExUnit checks the separate
  transport payloads.
- **Catalog decision** — Keep. This example isolates the read policy.
  The planned support case with evidence must also prove a file citation
  and replay of the existing intake.

### Telegram notes assistant

- **Item** — I09.
- **Scenario** — [telegram-notes-assistant](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/telegram_notes_assistant/README.md).
- **Check** — The 10-test command under Telegram case lookup includes this
  scenario and the catalog.
- **Evidence** — A replacement agent reads the original text from the
  chat's Local Realm. The second chat's Realm remains empty. Its agent
  rejects an update for the original chat.
- **Model** — Scripted evidence reviewer. ExUnit checks the reply
  destinations and exact saved bytes.
- **Catalog decision** — Keep. Telegram File Intake proves attachment
  replay into an Ash record. This proof checks chat-specific file roots
  and a read after agent restart.

### Web chat with history

- **Items** — I11 and R049.
- **Scenario** — [web-chat-history](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/web_chat_history/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/document_work/examples/telegram_file_intake lib/jido_lab/scenarios/team_communication/examples/web_chat_history lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner test/jido_lab_web/catalog_workbench_test.exs` passed all 17 tests.
- **Evidence** — A managed Chat Runtime room stores the message posted
  during a disconnected subscription. After reconnect, Jido UI projects
  all three messages in sequence. Replay adds no duplicate. The host
  denies a nonmember access to stored history. The second account opens
  a separate room and sees zero messages. The focused history and
  catalog recheck passed all eight tests.
- **Model** — Scripted evidence reviewer. ExUnit checks the sequence and
  rendered transcript. This proof uses the Jido UI text renderer.
- **Catalog decision** — Keep. Support Desk has case history in a
  durable Jido support agent. This proof uses a managed Chat room and
  subscription catch-up. Combine the ranked reconnect case with the
  same ordered transcript and separate account.

### Documentation patch worker

- **Item** — I14.
- **Scenario** — [coding-cli-task-runner](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner/README.md).
- **Check** — The 17-test command under Web chat with history includes
  the patch proof and the catalog.
- **Evidence** — The host binds a temporary Local directory to a file
  Realm and gives that same path to Harness. ExUnit checks the returned
  patch, exact README contents read from Realm, and the sibling checksum.
- **Model** — Scripted ACP provider and evidence reviewer.
- **Catalog decision** — Combine with I04. The same detached Harness
  entry point dispatches this run. A distinct step and test preserve the
  Realm and patch checks.

### Support case with evidence

- **Item** — I19.
- **Scenario** — [telegram-file-intake](../../journey_old/lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/README.md).
- **Check** — The 17-test command under Web chat with history includes
  the status and citation proof and the catalog.
- **Evidence** — A generated AshJido Action reads the case scoped to the
  Telegram account, chat, and sender. The agent checks the stored file's
  digest before it sends the case status and citation. Another chat or
  sender receives zero case details.
- **Model** — Scripted evidence reviewer. ExUnit checks the exact reply
  and both denied deliveries.
- **Catalog decision** — Combine with I01. The status command uses the
  same import record and Realm file from the intake recovery proof.

### Invoice approval

- **Items** — I12 and R048.
- **Scenario** — [invoice-approval](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval`
  passed both tests. The subsequent full Lab suite passed all 85 tests.
- **Evidence** — Jido UI rejects a click for the old revision. The
  generated AshJido Action also rejects the old signal and the unmatched
  amount before any bill is recorded. The valid action stores one bill
  ID and the correct amount. Replay preserves both values.
- **Model** — Scripted evidence reviewer. ExUnit checks the Ash record
  and the rendered surface.
- **Catalog decision** — Keep. Ticket Sorter covers revision-bound UI
  corrections. This proof also checks the approved revision at the Ash
  write boundary. Combine R048 because it tests the same invoice match
  and single bill after replay.

### Coding session console

- **Item** — I15.
- **Scenario** — [coding-session-console](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/coding_session_console/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/software_delivery/examples/coding_session_console lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner`
  passed all five tests. The subsequent full Lab suite passed all 87 tests.
- **Evidence** — The reconnected surface shows the same output, progress,
  and permission request in order. The UI denial reaches the ACP provider.
  The fixture records the selected denial option and creates no protected file.
- **Model** — Scripted ACP provider and evidence reviewer. ExUnit checks
  the rendered events, the provider's denial record, and the file.
- **Catalog decision** — Keep. This proof covers the interactive session
  journal and an operator decision. The detached runner covers result
  collection and cancellation.

### Cross-channel approval

- **Item** — I21.
- **Scenario** — [invoice-approval](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval`
  passed all three tests.
- **Evidence** — The Telegram adapter normalizes the request and the
  agent creates an Ash invoice. A different account cannot approve it
  from the web surface. The requesting account can approve it once.
  Replay leaves the recorded bill ID and revision intact.
- **Model** — Scripted evidence reviewer. ExUnit checks both account
  paths and the stored bill.
- **Catalog decision** — Combine with I12. Both tests check the same
  approval write. The cross-channel fixture adds trusted actor mapping.

### Recover a paused coding job

- **Item** — I22.
- **Scenario** — [recover-coding-job](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/recover_coding_job/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/software_delivery/examples/recover_coding_job test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests.
- **Evidence** — The first host stops after it stores a Harness patch
  in a Local Realm. The replacement reads the Ash job and checks the
  stored patch and approved input. It accepts once. A changed input
  leaves the job staged.
- **Model** — Scripted ACP provider and evidence reviewer. ExUnit checks
  the exact approved revision and the rejected write. The host restart
  runs within one BEAM.
- **Catalog decision** — Keep. Coding CLI Task Runner supplies the patch
  fixture. This proof checks staged artifact recovery and acceptance.

### Independent patch acceptance

- **Items** — I25 and R108.
- **Scenario** — [independent-patch-acceptance](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/independent_patch_acceptance/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/software_delivery/examples/independent_patch_acceptance test/jido_lab_web/catalog_workbench_test.exs`
  passed all seven tests.
- **Evidence** — Both Harness candidates pass their own tests. The fixed
  suite runs each exact commit from a separate checkout and rejects the
  test-weakening patch. It accepts the corrected formatter. Jido UI
  renders the two Ash verdicts with the full commit IDs.
- **Model** — Scripted ACP provider and evidence reviewer. ExUnit checks
  the rejection, acceptance, and commit labels.
- **Catalog decision** — Keep. The paused-job proof verifies a stored
  patch digest and approval. This proof uses a separate fixed suite to
  judge behavior.

### Meeting follow-up

- **Item** — R002.
- **Scenario** — [local-decision-log](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/local_decision_log/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/workspace_work/examples/local_decision_log`
  passed all three tests.
- **Evidence** — The Realm agent extracts two agreed tasks with the exact
  owners and due dates, omits a proposal, and reports the source line of
  an invalid date.
- **Model** — Scripted evidence reviewer. ExUnit checks the task list
  and date error.
- **Catalog decision** — Combine with R003. The same meeting records
  agent reads both inputs through the same file contract.

### Repository investigation

- **Items** — R004 and R006.
- **Scenario** — [workspace-repository-investigation](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/workspace_repository_investigation/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/research_and_analysis/examples/workspace_repository_investigation`
  passed both tests.
- **Evidence** — The Realm agent answers two source questions with exact
  lines. Missing and private functions fail. The changelog lists the
  two added user features from the local diff and omits the removed
  feature and internal log change.
- **Model** — Scripted evidence reviewer. ExUnit checks both reports
  and the missing-function errors.
- **Catalog decision** — Keep the existing Codebase Guide outline ID
  and combine the changelog. Both reports read the same local repository.

### Duplicate issue finder

- **Item** — R005.
- **Scenario** — [duplicate-issue-finder](../../journey_old/lib/jido_lab/scenarios/support/examples/duplicate_issue_finder/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/support/examples/duplicate_issue_finder`
  passed both tests.
- **Evidence** — The first five results contain both known duplicates
  for each of the two queries. An unrelated query returns no results.
- **Model** — Scripted evidence reviewer. ExUnit checks exact order,
  recall, and the empty result.
- **Catalog decision** — Keep. Ticket Sorter classifies a new ticket.
  This proof checks retrieval against a corpus.

### Documentation checks

- **Items** — R007 and R008.
- **Scenario** — [documentation-checks](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/documentation_checks/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/review_and_approval/examples/documentation_checks`
  passed both tests.
- **Evidence** — The Realm agent reports all three planted missing files
  with their source lines. It also identifies the exact field and image
  with missing labels in a local HTML page and accepts the corrected page.
- **Model** — Scripted evidence reviewer. ExUnit checks exact findings
  and the clean page.
- **Catalog decision** — Keep one documentation check with separate
  steps. Both checks read local documents and report findings.

### Discord thread recap

- **Item** — R009.
- **Scenario** — [eve-discord-agent-template](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_discord_agent_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/team_communication/examples/eve_discord_agent_template lib/jido_lab/scenarios/document_work/examples/receipt_reader`
  passed both tests.
- **Evidence** — The bundled Discord adapter normalizes ordinary
  messages and the mention. One REST command replies in the same thread
  with the exact three citations. Another thread and replay produce no
  extra reply.
- **Model** — Scripted evidence reviewer. ExUnit checks the REST route
  and reply.
- **Catalog decision** — Keep the Eve outline ID as a runnable example.
  The bridge checks relay and replay. This example reads thread context
  and checks the Discord adapter's reply.
- **Sharp edge** — LAB-EDGE-006.

### Structured search cards

- **Item** — R010.
- **Scenario** — [eve-tanstack-start-template](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/eve_tanstack_start_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/research_and_analysis/examples/eve_tanstack_start_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests.
- **Evidence** — Jido UI validates and renders three cards. LiveView
  ExUnit checks each link against its matching local preview. A missing
  destination shows a validation message with zero cards.
- **Model** — Scripted evidence reviewer. The example uses the Lab
  LiveView host.
- **Catalog decision** — Keep the Eve outline ID as a runnable example.
  It checks structured validation and rendered links.

### Receipt reader

- **Item** — R011.
- **Scenario** — [receipt-reader](../../journey_old/lib/jido_lab/scenarios/document_work/examples/receipt_reader/README.md).
- **Check** — The two-test command under Discord thread recap includes
  the receipt proof.
- **Evidence** — The Jido agent builds two PNG requests and sends them
  through the scripted Jido AI inference client. The grader finds all
  eight expected fields. A missing currency fails validation.
- **Model** — Scripted structured extraction. The fixture checks the
  image digest and supplies a stored object for each PNG.
- **Catalog decision** — Keep. This proof covers multimodal structured
  data and field-level scoring.

### Service incident

- **Items** — R012 and R029.
- **Scenario** — [eve-sre-agent-template](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/eve_sre_agent_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/software_delivery/examples/eve_sre_agent_template`
  passed both tests.
- **Evidence** — The agent finds the latency breach, matches the pool event
  to its deployment, and rejects the earlier banner change. It groups
  unsorted events by cause and cites the first event in each group.
  The Realm operation log records three reads and zero writes. An alert
  without a breach returns no diagnosis.
- **Model** — Scripted evidence reviewer. ExUnit checks the citations,
  operation counts, and rejected alert.
- **Catalog decision** — Keep the Eve outline ID and combine the log
  explainer. Both reports use the same incident evidence.

### Office imports

- **Items** — R013 and R018.
- **Scenario** — [office-imports](../../journey_old/lib/jido_lab/scenarios/document_work/examples/office_imports/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/document_work/examples/office_imports` passed
  both tests.
- **Evidence** — Jido returns two exact rows with date, integer, and Boolean
  values and rejects a nonnumeric count. The forwarding fixture yields
  three exact UTC times, one on the next day. A start without an offset fails.
- **Model** — Scripted evidence reviewer. ExUnit checks types and values.
- **Catalog decision** — Keep one example with separate import steps.
  Both cases normalize local office data and report an invalid entry.

### Policy evidence

- **Items** — R014, R017, R020, R024, and R033.
- **Scenario** — [policy-evidence](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/policy_evidence/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/review_and_approval/examples/policy_evidence`
  passed all three tests.
- **Evidence** — The agent reads a local policy pack through Realm and
  answers two questions with exact sections. The unknown topic fails.
  The draft and vendor answer audits each find both unsupported claims
  and retain the one supported claim. The support reply check accepts
  one cited reply and rejects two replies with incorrect or absent citations.
  The public-data check cites two exact estimate rows, including the row
  with a lower value than the draft claim. An absent year or metric
  produces no citation.
- **Model** — Scripted evidence reviewer. ExUnit checks each answer
  and claim verdict.
- **Catalog decision** — Keep the evidence checks in one example. The
  public-data route uses the same read-only Realm and checks structured
  row keys and values in a separate fixture.

### Text change review

- **Items** — R015 and R016.
- **Scenario** — [text-change-review](../../journey_old/lib/jido_lab/scenarios/document_work/examples/text_change_review/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/document_work/examples/text_change_review`
  passed its focused test.
- **Evidence** — The agreement comparison lists the exact added, removed,
  and changed sections. The accepted translation retains the glossary
  term and placeholders. The other one has the expected three findings.
- **Model** — Scripted evidence reviewer. ExUnit checks both variants
  and the agreement report.
- **Catalog decision** — Keep one review scenario with separate steps.
  Both compare a fixed source text with its candidate.

### Spreadsheet analyst

- **Item** — R019.
- **Scenario** — [spreadsheet-analyst](../../journey_old/lib/jido_lab/scenarios/document_work/examples/spreadsheet_analyst/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/document_work/examples/spreadsheet_analyst`
  passed both tests.
- **Evidence** — The agent reads numeric cells from the XLSX fixture.
  All ten answers match their source values. A header cell and a missing
  cell both fail.
- **Model** — Scripted evidence reviewer. ExUnit checks ten cell values
  and both unknown numeric references.
- **Catalog decision** — Keep. Office Imports validates table types.
  This proof reads the workbook container and cites exact cells.

### GitHub issue digest

- **Item** — I03.
- **Scenario** — [github-issue-digest](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/github_issue_digest/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/team_communication/examples/github_issue_digest test/jido_lab_web/catalog_workbench_test.exs`
  passed all seven tests.
- **Evidence** — Connect returns two fixture GitHub issues in one call.
  The digest cites both issue links. The scoped connection without
  repository access makes zero fixture calls.
- **Model** — Scripted evidence reviewer. ExUnit checks the issue list
  and call count.
- **Catalog decision** — Keep. Connect Catalog checks tool discovery.
  This proof calls the GitHub provider and checks authorization.
- **Sharp edge** — LAB-EDGE-004. The proof uses the documented workspace
  setup for Connect core and the provider.

### Repository guide search

- **Item** — R021.
- **Scenario** — [workspace-repository-investigation](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/workspace_repository_investigation/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/research_and_analysis/examples/workspace_repository_investigation`
  passed all three tests. The subsequent full Lab suite passed all 113 tests.
- **Evidence** — The Realm search returns both expected guides and
  verifies each result with a matching source line and excerpt. Recall
  and citation accuracy are both 2/2. An unrelated query returns no results.
- **Model** — Scripted evidence reviewer. ExUnit compares citations
  with the fixture answer.
- **Catalog decision** — Combine with the repository investigation.
  The guide search uses the same file Realm. Its measurements are a
  separate step.

### Gmail attachment index

- **Item** — I10.
- **Scenario** — [gmail-attachment-index](../../journey_old/lib/jido_lab/scenarios/document_work/examples/gmail_attachment_index/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/document_work/examples/gmail_attachment_index test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests.
- **Evidence** — The Gmail connector downloads two fixture attachments.
  Replaying pages preserves the two files, two manifest entries, and
  exact digests. An unsupported media type creates no file. A changed
  file fails replay.
- **Model** — Scripted evidence reviewer. ExUnit compares the exact
  bytes, paths, and manifest.
- **Catalog decision** — Keep. Telegram File Intake uses Chat delivery
  and Ash state. This proof uses Gmail references and a file manifest.
- **Sharp edge** — [LAB-EDGE-007](jido-sharp-edge-backlog.md#lab-edge-007--gmail-message-metadata-omits-the-attachment-reference).
  The fixture supplies the attachment IDs that Gmail message metadata omits.

### Support queue monitor

- **Item** — I13.
- **Scenario** — [support-queue-monitor](../../journey_old/lib/jido_lab/scenarios/support/examples/support_queue_monitor/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/support/examples/support_queue_monitor test/jido_lab_web/catalog_workbench_test.exs`
  passed all seven tests.
- **Evidence** — A Zendesk fixture response gives two open tickets and
  one pending ticket. After a provider error, the same UI surface retains
  both counts and the last success time and displays the failed refresh.
- **Model** — Scripted evidence reviewer. ExUnit compares the rendered
  values and both status messages.
- **Catalog decision** — Keep. The example tests the effect of a failed
  provider refresh on a status surface that already has valid data.

### Calendar scheduling bot

- **Items** — I16 and R023.
- **Scenario** — [calendar-scheduling-bot](../../journey_old/lib/jido_lab/scenarios/customer_coordination/examples/calendar_scheduling_bot/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/customer_coordination/examples/calendar_scheduling_bot lib/jido_lab/scenarios/review_and_approval/examples/policy_evidence test/jido_lab_web/catalog_workbench_test.exs`
  passed all ten tests.
- **Evidence** — The Calendar connector finds the only 30-minute opening
  shared by three fixture calendars. Chat posts it in the request thread.
  The agent ignores approval from the wrong user or thread. A valid
  approval checks all three calendars again and creates one event.
  Replay and a changed calendar create no additional event.
- **Model** — Scripted evidence reviewer. ExUnit compares the exact slot
  and the Slack, availability, and calendar write calls.
- **Catalog decision** — Keep the Slack-to-Calendar approval path.
  Combine R023 because this proposal finds and verifies the original
  rank's three-calendar slot.

### Inventory monitor

- **Item** — R026.
- **Scenario** — [inventory-monitor](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/inventory_monitor/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/inventory_monitor test/jido_lab_web/catalog_workbench_test.exs`
  passed all seven tests.
- **Evidence** — The subscriber receives exactly two Jido Signals for
  stock crossing below ten units. Initial low stock, duplicate and
  out-of-order revisions, and continued low stock send no extra alert.
- **Model** — Scripted evidence reviewer. ExUnit compares the signals
  the subscriber receives and the final stock snapshot.
- **Catalog decision** — Keep. The Zendesk monitor tests preservation
  of displayed state when a refresh fails. This proof tests alert
  delivery on a threshold crossing.

### Email triage

- **Item** — R022.
- **Scenario** — [email-triage](../../journey_old/lib/jido_lab/scenarios/customer_coordination/examples/email_triage/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/support/examples/ash_case_issue lib/jido_lab/scenarios/customer_coordination/examples/email_triage test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests.
- **Evidence** — Gmail metadata reads supply four fixture subjects.
  The connector writes one label per message. The grader flags the
  one urgent message the classifier misses. Metadata-only access
  records zero label writes.
- **Model** — Scripted evidence reviewer. ExUnit checks the saved
  labels and the independently seeded urgent IDs.
- **Catalog decision** — Keep. Gmail attachment import does read-only
  download and file persistence. This example tests classification
  and scope-checked writes.

### Ash case issue

- **Item** — I17.
- **Scenario** — [ash-case-issue](../../journey_old/lib/jido_lab/scenarios/support/examples/ash_case_issue/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/support/examples/ash_case_issue lib/jido_lab/scenarios/customer_coordination/examples/email_triage test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests.
- **Evidence** — An open case emits no qualifying notification. AshJido
  publishes one signal on escalation. The worker opens one fixture
  GitHub issue and saves its number to Ash. A replacement worker
  replays the same signal and reads the existing number.
- **Model** — Scripted evidence reviewer. ExUnit checks the notification,
  the stored number, and the complete list of provider writes.
- **Catalog decision** — Keep. The example tests how an Ash notification
  starts work and how a new worker uses the stored result on replay.

### Reviewed Docs revision

- **Items** — I18 and R089.
- **Scenario** — [connect-review-write](../../journey_old/lib/jido_lab/scenarios/document_work/examples/connect_review_write/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/document_work/examples/connect_review_write test/jido_lab_web/catalog_workbench_test.exs`
  passed all seven tests.
- **Evidence** — Connect rejects a changed prepared request before it
  reaches the provider. The source revision changes after the first
  review. The first write sees a revision conflict. A refreshed UI
  rejects the old approval and sends one current approval. The provider
  accepts one revision with both authors' changes. The Realm draft and
  diff match it.
- **Model** — Scripted evidence reviewer. ExUnit compares the accepted
  document, exact diff, UI revision, and write journal.
- **Catalog decision** — Combine with the planned connector write under
  its stable ID. The same scenario also proves the concurrent edit
  contract in R089.
- **Sharp edge** — [LAB-EDGE-002](jido-sharp-edge-backlog.md#lab-edge-002--a-route-can-apply-reply-fields-to-state-after-external-writes).
  Returning a partial revision from the draft stage failed required
  state validation after the Realm writes. The action now returns full
  state.

### Docs batch request encoding

- **Contract** — Write a Markdown draft and verify headings, table cells, and
  links through the Google Docs provider.
- **Blocker** — The Connect action accepts `insert_text` and sends that key
  unchanged. The Google REST schema expects `insertText`, which the Connect
  validator rejects. A local plug captured the outgoing request.
- **Decision** — Keep the proof pending provider compatibility. The nearby
  [reviewed Docs revision](#reviewed-docs-revision) checks write approval with
  a fixture client. It does not verify the Google REST request.
  [LAB-EDGE-009](jido-sharp-edge-backlog.md#lab-edge-009--google-docs-batch-validation-and-transport-use-different-operation-names)

### dbt business questions

- **Status** — Retired. Required the Node-hosted DuckDB fixture.
- **Items** — R030.
- **Check** — `mix test lib/jido_lab/scenarios/eve_templates/eve_data_agent_template`
  passed all three tests. In a temporary copy of the project, `dbt build`
  with adapter `dbt-duckdb` 1.11.1 built all three views.
- **Evidence** — The scripted model receives the dbt descriptions and
  selects one metric for each of twenty questions. The agent executes
  the selections in read-only DuckDB. Separate reference SQL produces
  a score of 18 out of 20 and lists both mismatches. The correct plan
  returns all twenty expected values. An unknown metric fails and a
  write probe leaves the database digest unchanged.
- **Catalog decision** — Keep the original ID. This example tests
  model selection and read-only query grading. It shares the runner
  with the revenue chart example.

### Verified revenue chart

- **Status** — Retired. Required the Node-hosted Postgres fixture.
- **Items** — R031.
- **Check** — `mix test lib/jido_lab/scenarios/eve_templates/eve_data_analyst_template`
  passed both tests. The live workbench ran the scenario and passed both
  checks through its **Verify example** control.
- **Evidence** — A scripted model returns an eighteen-month chart and
  explains the 20,000-cent increase from May to June 2026. Every
  period, value, and bar length matches the reference. A separate
  Postgres ledger query checks the series and the change. The grader
  rejects a wrong month and a wrong change. Postgres rejects the write
  probe in its read-only transaction.
- **Catalog decision** — Keep the original ID. This example tests
  chart and explanation verification. It shares the runner with the
  dbt questions example.

### Browser form and screenshot QA

- **Status** — Retired. Required Playwright Chromium.
- **Items** — R034 and R035.
- **Check** — `mix test lib/jido_lab/scenarios/agents/browser_form_and_visual_qa test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests. The live workbench completed both steps and
  passed its three ExUnit tests.
- **Evidence** — Chromium submits one request. The Jido agent saves the
  matching receipt, including the submitted fields, in Realm. An empty
  email sends zero requests and saves no receipt. The screenshot check
  finds both planted changes, in the summary and actions regions, with
  zero differences elsewhere. An unchanged dashboard has zero differences.
- **Model** — Scripted structured form fields and scripted screenshot
  review. ExUnit checks the fixture's POST journal, the Realm receipt,
  and the measured pixel differences.
- **Catalog decision** — Combine both ranks in one workbench. Each proof
  has its own step and assertions. Both use the same local fixture and
  Playwright Chromium runner.
  · [Browser compatibility](jido-sharp-edge-backlog.md#lab-edge-010--jido-browser-requires-jido-v2)
  · [Realm grants](jido-sharp-edge-backlog.md#lab-edge-011--a-realm-binding-accepts-a-file-operation-name-as-a-grant)

### Desktop office exports

- **Status** — Retired. Required an Electron editor.
- **Items** — R036 and R037.
- **Check** — `mix test lib/jido_lab/scenarios/agents/desktop_office_exports test/jido_lab_web/catalog_workbench_test.exs`
  passed all ten tests. The live workbench completed both exports and
  passed all four ExUnit tests. The desktop runtime was verified on macOS.
- **Evidence** — The Jido agent uses the Electron window to save an XLSX
  with two numeric cells and a `SUM` formula. It also exports a DOCX
  with two heading levels and an external hyperlink. A separate reader
  checks the workbook cells, saved formula, cached total, paragraph
  styles, and hyperlink target. It rejects a shorter formula range and
  a document with a missing heading style and a different link.
- **Model** — Scripted evidence reviewer. ExUnit decides the verdict
  from the files the editor saved.
- **Catalog decision** — Combine the two proofs in one workbench with
  separate steps and tests. Both use one desktop editor and file reader.
  Keep the spreadsheet analyst for its distinct cell citation proof.

### Chess endgames

- **Status** — Retired. Required a JavaScript rules engine.
- **Item** — R038.
- **Check** — `mix test lib/jido_lab/scenarios/agents/chess_endgames lib/jido_lab/scenarios/planning_and_monitoring/examples/map_routing test/jido_lab_web/catalog_workbench_test.exs`
  passed all twelve tests. The live chess workbench scored two wins and
  passed all three ExUnit tests.
- **Evidence** — The agent plays `Ra8#` in one move. The queen endgame
  takes two moves against either legal defense after `Kf3`. A fresh
  chess board validates each move and scores checkmate. A one-move
  limit, an illegal move, and a line without mate all score zero.
- **Model** — Scripted evidence reviewer. ExUnit checks the actual
  moves, scores, and both queen defenses.
- **Catalog decision** — Keep this entry for legal move replay,
  adversarial defense, and scoring within a move limit.

### Nonogram solver

- **Item** — R039.
- **Check** — `mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/nonogram_solver test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests. The live workbench completed both puzzles and
  passed its three ExUnit tests.
- **Evidence** — The Jido agent returns the two reference grids. A
  separate grader checks every row and column. It rejects a moved cell
  that still satisfies every row clue. Contradictory clues return no grid.
- **Model** — Scripted evidence reviewer. ExUnit compares the exact
  grids and checks the grader's rejection reasons.
- **Catalog decision** — Keep this entry for the row and column
  constraint proof. It needs a distinct fixture and grader.
  [Scenario](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/nonogram_solver/README.md)
  · [ExUnit](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/nonogram_solver/scenario_test.exs)

### Map routing

- **Item** — R040.
- **Check** — `mix test lib/jido_lab/scenarios/agents/chess_endgames lib/jido_lab/scenarios/planning_and_monitoring/examples/map_routing test/jido_lab_web/catalog_workbench_test.exs`
  passed all twelve tests. The live routing workbench completed both
  routes and passed all three ExUnit tests.
- **Evidence** — The agent finds the 7-minute route from Depot through
  River and Market. Closing the Market road changes the route to the
  11-minute path through Hill. A separate grader adds the segment times
  and compares them with the reference costs. It rejects closed, missing,
  and slower roads. Disconnected places return no route.
- **Model** — Scripted evidence reviewer. ExUnit checks the actual
  segments and exact travel times.
- **Catalog decision** — Keep this entry for directed weighted graphs,
  route changes after a road closure, and cost grading.
  [Scenario](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/map_routing/README.md)
  · [ExUnit](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/map_routing/scenario_test.exs)

### Agent documentation reader

- **Item** — R041.
- **Check** — `mix test lib/jido_lab/scenarios/research_and_analysis/examples/documentation_reader test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests. The live workbench reported five exact matches
  and passed both ExUnit tests.
- **Evidence** — The agent sends the local Rat Stack guide and five questions
  through the Jido inference client. The response selects `search`, `read`,
  `backlinks`, `neighbors`, and `path`, with exact arguments and source URLs.
  ExUnit rejects a wrong tool, missing depth, and an unrelated citation.
  The five sets of argument names match the public API schema.
- **Model** — Scripted structured plans. The runtime reads the local Markdown
  fixture and makes zero Rat Stack tool calls.
- **Catalog decision** — Keep this entry for grading plans from prose
  documentation. The Connect catalog example tests descriptor lookup.
  [Scenario](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/documentation_reader/README.md)
  · [ExUnit](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/documentation_reader/scenario_test.exs)
  · [Rat Stack agent guide](https://ratstack.sh/llms.txt)
  · [Rat Stack API schema](https://ratstack.sh/openapi.json)

### Research brief and notebook

- **Status** — Retired. The combined proof ran Vega in Node.
- **Items** — R042 and R043.
- **Check** — `mix test lib/jido_lab/scenarios/agents/research_reproducibility test/jido_lab_web/catalog_workbench_test.exs`
  passed all twelve tests. The live workbench displayed the SVG,
  completed both guided checks, and passed all six ExUnit tests.
- **Evidence** — The brief answers three questions against four fixed
  passages. The grader checks the value and the supporting references
  for each claim. It detects a wrong value and an unrelated passage
  independently. The notebook saves the model's script and input in
  Realm. Running those bytes in a second Realm reproduces the exact SVG.
  The grader checks both labels and bar widths against the data. It
  detects a different replay and a changed bar with the original label.
  Changing the observations changes the chart and still permits replay.
- **Model** — Scripted claims and script through the Jido inference
  client. The notebook executes the supplied script fixture with Vega.
- **Catalog decision** — Combine the two proofs around one study. Keep
  separate checks for passage support and reproduction from saved files.

### Weather briefing

- **Contract** — Run a standalone Jido agent against a fixed forecast.
  Check each reported local time, temperature, wind speed, and condition.
- **Evidence** — The workbench shows snow, clear skies, and rain on the
  three expected hours. ExUnit checks every value in imperial mode,
  checks metric mode, and checks that an unknown code returns an error.
- **Decision** — Keep `weather-briefing` for forecast units and local
  times. It uses a local fixture and scripted model review.
  [Scenario](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/weather_briefing/README.md)
  · [ExUnit](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/weather_briefing/scenario_test.exs)

### Mem0 package compatibility

- **Item** — R027.
- **Scenario** — [eve-mem0-template](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_mem0_template/README.md).
  The outline calls for the Mem0 fixture adapter.
- **Check** — An isolated Mix project with the Lab's Jido checkout and
  the Mem0 adapter path fails during `mix deps.get`. The Memory package
  declares incompatible Core and Zoi versions.
- **Sharp edge** — [LAB-EDGE-008](jido-sharp-edge-backlog.md#lab-edge-008--the-mem0-adapter-depends-on-memory-built-for-jido-v2).
  The scenario needs a Mem0 path compatible with Jido V3 before an agent
  and test can run through the planned adapter.

### Slack mention replay

- **Item** — R028.
- **Scenario** — [eve-slack-agent-template](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_slack_agent_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/team_communication/examples/eve_slack_agent_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all seven tests.
- **Evidence** — The Slack adapter normalizes three deliveries. The Lab
  host admits the unique mention to Jido. The transport gets exactly one
  reply with the source thread ID. The second channel gets no reply.
- **Model** — Scripted evidence reviewer. ExUnit checks the admitted
  delivery count and exact outbound transport journal.
- **Catalog decision** — Keep the stable Eve ID. This proof covers
  admission and replay of Slack mentions. Calendar Scheduling covers
  explicit approval and an availability check.

### Scheduled release brief

- **Items** — I20, R044, and R080.
- **Scenario** — [slack-company-brain-template](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/slack_company_brain_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/team_communication/examples/slack_company_brain_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests.
- **Evidence** — A test clock shows zero calls before the due time.
  Connect reads one GitHub issue and two Docs revisions under the
  requester's identity. One Docs call returns forbidden. The archived
  brief cites the available revision and issue. The original Slack
  thread receives matching bytes. The replay adds no file or post.
  The news radar uses Jido Timer cron calculations with a separate test
  clock. A jump from minute 5 to minute 16 posts both overdue alerts with
  their original due times. The early tick, repeated minute 5,
  and older minute 15 each add zero posts.
  The full run has zero missed, duplicate, or unexpected alerts. A
  separate counter check detects one of each in a faulty delivery trace.
- **Model** — Scripted evidence reviewer. ExUnit compares the exact
  text, destinations, source permissions, artifact count, and news alerts.
- **Catalog decision** — Combine the ranked news proof and release brief
  under the existing Eve plan ID. Each guided step has its own ExUnit
  assertions for the timing and Slack effects.
- **Sharp edge** — [LAB-EDGE-012](jido-sharp-edge-backlog.md#lab-edge-012--agent-declaration-corrections-can-require-a-server-restart)
  records the dev reload failure and successful restart.

### Slack preference recall

- **Items** — R046 and R050.
- **Scenario** — [eve-memory-agent-template](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_memory_agent_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/team_communication/examples/eve_memory_agent_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests. The browser workbench passed all three scenario tests.
- **Evidence** — The Slack adapter normalizes the same question from two
  users, two channels, and two installations. The agent reads only the
  record for the normalized scope. The model produces four correct recalls
  and three correct empty replies. No fixture preference appears outside
  its scope in the captured prompts or Slack posts. A response that omits
  the supplied preference scores zero recalls. Separate fault checks detect
  a private fixture value in another user's model prompt and Slack reply.
- **Model** — Scripted responses through the Jido inference client. ExUnit
  checks the exact replies, destinations, recall score, and leak counts.
- **Catalog decision** — Combine recall evaluation and Slack preference
  memory in the existing Eve plan. Keep personal records in direct messages
  and channel conventions in their channel and its threads.
- **Sharp edge** — [LAB-EDGE-012](jido-sharp-edge-backlog.md#lab-edge-012--agent-declaration-corrections-can-require-a-server-restart)
  records a second reload failure after a reply route gained its signal source.

### Voice reminder approval

- **Items** — R051.
- **Scenario** — [eve-voice-template](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/eve_voice_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/eve_voice_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests. The browser workbench passed both scenario tests.
- **Evidence** — The scripted model extracts the reminder title and time
  from the fixture transcript. The final assistant playback of “approve,”
  the final transcript from another session, and the partial transcript
  from the current session each leave the proposal pending. The final
  microphone approval and its replay cause one Timer schedule attempt.
  The test clock delivers the signal once at 13:05 UTC and zero times before it.
- **Model** — Scripted transcription, speech synthesis, and structured
  generation through the Jido inference client. The audio clips use
  synthetic PCM values. ExUnit checks the committed stages and the exact
  scheduled signal at the Timer adapter.
- **Catalog decision** — Keep the existing Eve plan. The fixture checks
  which voice input can approve a delayed action. The scheduled release
  brief checks timing and delivery for periodic alerts.

### Weekly maintainer digest

- **Items** — R052.
- **Scenario** — [kody-eve-template](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/kody_eve_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/team_communication/examples/kody_eve_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests. The browser displayed the guide, agent source,
  run evidence, and two passing scenario tests.
- **Evidence** — The Monday clock sends one email citing open issues
  #41 and #43. A signed maintainer comment gets one reply on issue #41.
  Replaying the clock and comment adds zero effects. An administrator on
  another repository and an account whose role lookup fails make zero
  issue reads and writes.
- **Model** — Scripted evidence reviewer. ExUnit checks the exact
  fixture mailbox and GitHub call journal.
- **Catalog decision** — Keep the existing Eve plan. It tests the
  repository role that allows an issue reply. The GitHub issue digest
  tests credential scopes for reads. The scheduled release brief tests
  source revocation and delivery to Slack.

### Python task service

- **Status** — Retired. Required a Python service.
- **Items** — R053.
- **Scenario** — `eve-agent-python-template`.
- **Check** — `mix test lib/jido_lab/scenarios/eve_templates/eve_agent_python_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests. The browser displayed the guide, HTTP client
  source, run evidence, and two passing scenario tests.
- **Evidence** — The Python HTTP service commits one SQLite record then
  drops the first response. The client reuses the same key and receives
  the stored ID. The list tool reports the exact title and due date.
  The reply cites the same ID. The fixture uses Python's standard
  library so the default run needs no additional Python packages.
- **Model** — Scripted ReAct tool calls through Jido's inference client.
  ExUnit checks both successful tool results, the stored record, and
  the provider journal for the two HTTP requests.
- **Catalog decision** — Keep the stable Eve plan. The meeting
  follow-up proof extracts file records. This proof checks a write
  whose HTTP response is lost after the service commits it.
- **Sharp edge** — [LAB-EDGE-013](jido-sharp-edge-backlog.md#lab-edge-013--the-v3-migration-guide-omits-the-new-location-for-tool-context)
  records the missing V3 migration guidance for request-scoped tool
  context.

### Model council benchmark

- **Items** — R054.
- **Scenario** — [eve-llm-council-template](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/eve_llm_council_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/research_and_analysis/examples/eve_llm_council_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests. The browser displayed the report, guide, Flow
  source, and three passing scenario tests.
- **Evidence** — Four parallel workers and a judge spend the same
  simulated 1000 µUSD per question as the single model. The report
  measures elapsed agent turn time, lists both answers, and scores
  them against a fixed answer key. The key rejects the wrong majority
  answer. A lower cap fails the turn.
- **Model** — Six scripted models through Jido's inference client.
  ExUnit checks the worker answers, the independent grades, both costs,
  and the elapsed-time evidence.
- **Catalog decision** — Keep the existing Eve plan. It compares a
  parallel model graph against a baseline with the same cost cap. The
  independent patch acceptance proof grades checked-out code.

### Shared drive snapshot review

- **Items** — R055.
- **Scenario** — [eve-vercel-drives-starter](../../journey_old/lib/jido_lab/scenarios/document_work/examples/eve_vercel_drives_starter/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/document_work/examples/eve_vercel_drives_starter test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests. The browser displayed the saved note, guide,
  drive source, and two passing scenario tests.
- **Evidence** — The original read-only Realm snapshot still reads 09:00
  after the fixture drive changes to 10:00. Its approval writes nothing.
  The refreshed agent rejects approval of the old draft. One current
  approval saves a note with the exact new source revision. Replay
  adds zero writes. A later snapshot reads the saved note.
- **Model** — Scripted evidence reviewer. ExUnit checks the snapshot
  revision, exact file contents, and write journal.
- **Catalog decision** — Keep the existing Eve plan. The reviewed Docs
  revision proof writes to the source document through Connect. This
  proof keeps two Realm mounts read-only and publishes a separate note
  through the serial fixture drive owner.

### Approved release notes

- **Items** — R056.
- **Scenario** — [eve-content-agent-template](../../journey_old/lib/jido_lab/scenarios/content_publishing/examples/eve_content_agent_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/content_publishing/examples/eve_content_agent_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests. The browser displayed the approved text,
  source citation, guide, agent source, and two passing scenario tests.
- **Evidence** — A normalized Slack request starts a draft from one
  Notion source. The agent rejects a banned word and an incorrect
  retention claim independently. The 24-hour draft becomes stale when
  the source changes to 48 hours. Old and wrong-writer approvals make
  zero writes. One current approval saves the 48-hour claim with the
  updated source link and revision. Replay adds zero pages.
- **Model** — Scripted structured generation through Jido's inference
  client. ExUnit checks the exact provider input, writer, and page count.
- **Catalog decision** — Keep the stable Eve plan. This proof tests
  style and a grounded claim on Slack-to-Notion publication. The Docs
  approval proof tests revision conflicts on edits to a source document.
- **Sharp edge** — [LAB-EDGE-014](jido-sharp-edge-backlog.md#lab-edge-014--the-notion-page-handler-drops-the-oauth-access-token)
  records the missing OAuth token at the page handler. The default
  fixture uses the declared internal-token profile.

### Reviewed CMS publication

- **Items** — R057.
- **Scenario** — [eve-contentful-agent-template](../../journey_old/lib/jido_lab/scenarios/content_publishing/examples/eve_contentful_agent_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/content_publishing/examples/eve_contentful_agent_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests. The workbench displayed the report, guide,
  Connect action source, and three passing scenario tests.
- **Evidence** — A normalized Slack approval from the assigned editor
  selects Contentful revision 8. Old and unassigned approvals and the
  early tick send zero publish requests. The due tick sends one versioned
  request under the editor's identity, and replay sends zero more.
  A second test advances the draft to version 9 after approval. The
  provider fixture rejects the version 8 request without publication.
- **Model** — Scripted evidence reviewer. An in-process HTTP fixture
  records the publish request and enforces the revision check.
- **Catalog decision** — Keep the stable Eve plan. This proof covers a
  scheduled CMS publish with an approval identity and a provider revision
  check. R056 creates a separate Notion page from reviewed source material.

### Sanity release review

- **Items** — R058.
- **Scenario** — [sanity-copilot-eve-template](../../journey_old/lib/jido_lab/scenarios/content_publishing/examples/sanity_copilot_eve_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/content_publishing/examples/sanity_copilot_eve_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all ten tests. The workbench showed the review, guide, editor
  source, and four passing scenario tests. The full Lab suite passed 188 tests.
- **Evidence** — The agent reads the draft from Sanity and the source from
  Notion Connect. One approved patch carries the reviewed draft revision,
  the supported claim, and the Notion citation. Replay sends zero more
  requests. The schema records zero deployments. The fixture also records
  zero mutation requests for an unsupported claim and a 409 response for a
  concurrent draft edit.
- **Model** — An independent scripted reviewer returns separate draft and
  schema verdicts through the Jido inference client. The tests check the
  exact request and both stores.
- **Catalog decision** — Keep the stable Eve plan. This proof tests a draft
  patch and a separate declined schema change. R057 tests scheduled
  publication of an existing Contentful revision.

### MCP task recovery

- **Items** — R059.
- **Scenario** — [mcp-task-recovery](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/mcp_task_recovery/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/agent_operations/examples/mcp_task_recovery lib/jido_lab/scenarios/workspace_work/examples/local_decision_log test/jido_lab_web/catalog_workbench_test.exs`
  passed all 13 tests. The workbench showed the retained task, report,
  guide, worker source, and three passing scenario tests. The full Lab
  suite passed 192 tests.
- **Evidence** — ArborMCP gives the report task an ID. The original Jido
  worker puts it in `input_required` and stops. The same task still waits
  after an unknown input response. A replacement with the same agent ID
  gets the accepted input and completes the original task. Replay preserves
  the original report. An unsupported format ends the same task with an error.
- **Model** — Scripted evidence review. ExUnit checks the MCP task ID, state
  transitions, exact report, and worker process replacement.
- **Catalog decision** — Keep a separate scenario. The ArborMCP task store
  owns the input and result. The existing Harness recovery stores an
  artifact and accepts it after a host restart.
- **Sharp edge** — [LAB-EDGE-015](jido-sharp-edge-backlog.md#lab-edge-015--the-mcp-bridge-guide-names-the-previous-arbormcp-version)
  records the bridge guide version mismatch. This proof uses the
  ArborMCP version already resolved by the Lab.

### Authorized decision memory

- **Items** — R060. The kept scenario also covers I06 and R003.
- **Scenario** — [local-decision-log](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/local_decision_log/README.md).
- **Check** — The 13-test command under MCP task recovery includes this
  scenario and the catalog. The workbench showed the blocked proposal,
  approved revision, source, and four passing scenario tests.
- **Evidence** — The Friday proposal conflicts with the seeded Thursday
  decision. The agent checks caller identity from the host and rejects
  a request with a forged reviewer name. The authorized caller adds one
  dated revision. The old revision remains readable. A stale revision
  adds no notes. The same proposal then writes one dispatch that cites
  the new note. ExUnit checks both Memory and Local Realms.
- **Model** — Scripted evidence review. The checks read the exact note
  and dispatch files.
- **Catalog decision** — Combine with the existing decision log. The new
  policy step reads the same dated records and demonstrates when the
  agent can act on a proposal.

### Agent registry installation

- **Items** — R061.
- **Scenario** — [agent-registry](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/agent_registry/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/workspace_work/examples/agent_registry lib/jido_lab/scenarios/agent_operations/examples/connect_schema_drift test/jido_lab_web/catalog_workbench_test.exs`
  passed all 12 tests. The workbench showed the installed checksums,
  tool scope, manifest source, and three passing scenario tests. The full
  Lab suite passed all 198 tests.
- **Evidence** — Two separate Realm file sandboxes install the fixed
  manifest. Readback matches both SHA-256 digests. The agent applies the
  manifest's tool scope and returns the guide. The output guard blocks
  the model's request to run the draft writer. Neither sandbox contains
  a draft. The modified package fails before any file is written.
- **Model** — Scripted ReAct model through the Jido inference client.
  ExUnit checks the exposed tool, rejection trace, and installed files.
- **Catalog decision** — Keep a separate entry. The skill package example
  reads one reference and checks path scope. This proof checks fixed package
  bytes and tool scope across two installs.

### MCP tool migration

- **Items** — R062.
- **Scenario** — [connect-schema-drift](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/connect_schema_drift/README.md).
- **Check** — The 12-test command under Agent registry installation
  includes this scenario and the catalog. The workbench showed the new
  field, stale plan rejection, source, and three passing scenario tests.
- **Evidence** — Version 2 requires `currency`. A prepared version 1
  approval fails before provider dispatch. A new endpoint generation and
  plan allow the version 2 request. Each fixture stores one order. The
  comparison checks reference, amount, and currency. A changed version 1
  default exposes a difference.
- **Model** — Scripted evidence review. ExUnit checks the schema hashes,
  call count, exact provider records, and comparison.
- **Catalog decision** — Keep the schema-drift entry and add the migration
  proof to it. The Connect catalog example only discovers metadata.

### Batch job monitor

- **Items** — R063.
- **Scenario** — [v3-job-recovery](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/v3_job_recovery/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/agent_operations/examples/v3_job_recovery test/jido_lab_web/catalog_workbench_test.exs`
  passed all nine tests. The workbench showed the queue source, run
  evidence, and three passing scenario tests. The full Lab suite passed
  all 201 tests.
- **Evidence** — A new Jido instance restores the same agent address,
  pending job, attempt count, and alert from a temporary file store.
  A second worker error keeps one alert. Attempt three records one
  completion. A new attempt signal for the same job ID makes no worker
  call. The next instance restores the empty queue and the same records.
  When all attempts fail, the queue still holds the job with one alert
  and no receipt. The instance restarts run within one BEAM VM.
- **Model** — Scripted evidence review. ExUnit checks each worker call,
  replay, and actual restored state.
- **Catalog decision** — Implement the existing `v3-job-recovery` plan.
  Its planned checkpoint and single completion also test the batch monitor.
- **Sharp edge** — [LAB-EDGE-002](jido-sharp-edge-backlog.md#lab-edge-002--a-route-can-apply-reply-fields-to-state-after-external-writes)
  records the full-state requirement when an action returns a partial update.

### Interrupted phone handoff

- **Items** — R064.
- **Scenario** — [phone-handoff](../../journey_old/lib/jido_lab/scenarios/support/examples/phone_handoff/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/support/examples/phone_handoff`
  passed three tests. The workbench displayed the interrupted transcript,
  the handoff, the guide, the call source, and three passing tests.
- **Evidence** — A Conversation Relay JSON fixture interrupts a greeting
  at 640 ms. The Jido agent records the heard prefix and final caller prompt.
  It emits one `end` frame with a reason code and fixture call reference.
  An interim prompt, a regular caller response, and a repeated request
  each produce zero handoff frames. No network or phone service runs.
- **Model** — Scripted evidence review.
- **Catalog decision** — Keep a separate example. The Eve voice template
  verifies trusted approval and reminder delivery. This proof verifies
  interrupted playback and the provider's handoff message format.

### Audit receipt rebuild

- **Items** — R066.
- **Scenario** — [audit-receipts](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/audit_receipts/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/review_and_approval/examples/audit_receipts`
  passed four tests. The workbench displayed the receipt and approval
  references, guide, projector source, and four passing tests.
- **Evidence** — Two fresh Jido agents read eight records from the same
  in-memory Signal Bus log. Two repeated event IDs add zero receipts.
  Both agents return the two matching approvals and completion receipts
  in the same order. A stale revision and a completion without approval
  are excluded. A conflicting duplicate or incomplete approval stops the
  projection and returns no partial history.
- **Model** — Scripted evidence review.
- **Catalog decision** — Keep a separate example. The Ash case example
  checks that a repeated notification does not create another issue.
  This proof reconstructs approved history from the original records.

### Shared shopping line and support refund

- **Items** — R047 and R076.
- **Scenario** — [eve-commerce-platform-template](../../journey_old/lib/jido_lab/scenarios/commerce/examples/eve_commerce_platform_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/commerce/examples/eve_commerce_platform_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests. Both scenario tests also passed in the browser workbench.
- **Evidence** — Two shoppers send messages to one Telegram client. The
  two fixture chats receive their own carts and watches. Cross-account
  checkout approval produces zero payment attempts. The owner approves and
  replays the update. The ledger records one charge for the approved amount.
  The agent rejects the expired order and the other shopper's request before
  it calls the refund operation.
  The eligible request stays pending through a shopper's review attempt.
  Support approval and its replay produce one refund at the charged amount.
- **Model** — Scripted evidence review. ExUnit checks the Telegram replies,
  approved total, eligibility and role gates, and actual payment attempts.
- **Catalog decision** — Combine both contracts in the existing Eve commerce
  plan. The support refund uses the order from the shared shopping line.

### Fixture Slack coding session

- **Items** — I24 and R081.
- **Scenario** — [eve-coding-agent-template](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/eve_coding_agent_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/software_delivery/examples/eve_coding_agent_template lib/jido_lab/scenarios/software_delivery/examples/independent_patch_acceptance test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests.
- **Evidence** — The agent resolves the named fixture GitHub issue and
  rejects an absent one. The interactive Harness fixture patches the
  assigned Realm checkout where the baseline test fails. The workbench
  reports the branch, diff, and passing test with the same checked
  commit. The sibling's HEAD, working tree, and file checksum stay the
  same.
- **Model** — Scripted ACP provider and evidence reviewer. ExUnit checks
  the real Git revision, displayed evidence, and fixture test exit code.
- **Catalog decision** — Combine with the stable Eve coding plan. Keep
  the console and patch acceptance proofs for their distinct permission
  and independent grading contracts.

### Customer onboarding assistant

- **Items** — I23 and R074.
- **Scenario** — [customer-onboarding-assistant](../../journey_old/lib/jido_lab/scenarios/customer_coordination/examples/customer_onboarding_assistant/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/customer_coordination/examples/customer_onboarding_assistant test/jido_lab_web/catalog_workbench_test.exs`
  passed all seven tests.
- **Evidence** — The agent reads a fixture HubSpot order and saves a
  Google Docs checklist for 10 seats. After the order changes, the old
  UI approval records no Ash approval and sends no Slack post. The
  refreshed draft has 14 seats. One current approval saves its revision
  through AshJido and sends the matching checklist and Docs reference.
  Replay adds no post.
- **Model** — Scripted evidence reviewer. ExUnit compares both stored
  drafts, the approved revision, and the exact Slack post.
- **Catalog decision** — Keep the CRM-to-Docs-to-Slack flow. Combine R074
  with the same source change and approval assertions.

### Documentation Software Factory

- **Items** — I26, R099, and the original Software Factory brief.
- **Scenario** — [eve-software-factory-template](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/eve_software_factory_template/README.md).
- **Check** — `mix test lib/jido_lab/scenarios/software_delivery/examples/eve_software_factory_template test/jido_lab_web/catalog_workbench_test.exs`
  passed all eight tests.
- **Evidence** — Repeated fixture issue delivery creates one Ash job.
  UI rejection starts zero coding runs. The first Harness candidate
  passes a weakened test. A separate checkout rejects that commit.
  The next worker saves its patch to Realm and stops. A replacement
  checks the saved commit and passes the requested test. Connect
  records one draft PR and zero merges. Chat sends one Slack receipt.
  Replay adds no effects. The sibling repository stays clean.
- **Model** — Scripted ACP provider and evidence reviewer. ExUnit checks
  the Git branch, Ash job, fixture test, and provider journals. The
  draft PR cites the approval and the exact reviewed and tested commit.
- **Catalog decision** — Promote the existing Eve outline and combine
  the integration and original recovery case. Keep the smaller
  recovery and acceptance proofs for their distinct failure cases.
