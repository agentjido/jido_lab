# Jido sharp-edge backlog

Record problems found while building or verifying Lab examples. Keep this
file for maintainer review. The Lab proof can use another supported public
path if it still tests the promised behavior.

Search by package, API, and symptom before adding an item. Give each distinct
problem a stable ID. Record the first example that exposed it and append
other affected examples to the same item. Use synthetic inputs and remove
credentials and private data from evidence.

## Upstream review

All 18 PRs in this batch merged on November 24, 2026. Findings 009, 017,
018, and 019 have earlier fixes recorded below.

| Finding | Change | Pull request |
| --- | --- | --- |
| 001 | Document agent and host file results | [jido_realm #45](https://github.com/agentjido/jido_realm/pull/45) |
| 002 | Clarify route state and reply mapping | [jido #550](https://github.com/agentjido/jido/pull/550) |
| 003 | Clarify resolvable runtime addresses | [jido #548](https://github.com/agentjido/jido/pull/548) |
| 004 | Fix provider dependency setup guidance | [jido_connect #141](https://github.com/agentjido/jido_connect/pull/141) |
| 005 | Diagnose cancellation transport log | [jido_harness #103](https://github.com/agentjido/jido_harness/pull/103) |
| 006 | Document migration to bundled Discord | [jido_chat_discord #34](https://github.com/agentjido/jido_chat_discord/pull/34) |
| 007 | Retain Gmail attachment references | [jido_connect #143](https://github.com/agentjido/jido_connect/pull/143) |
| 008 | Restore Mem0 compatibility with Jido V3 | [jido_memory_mem0 #2](https://github.com/agentjido/jido_memory_mem0/pull/2) |
| 010 | Document standalone Browser migration to Core | [jido #547](https://github.com/agentjido/jido/pull/547) |
| 011 | Validate Realm grants during binding | [jido_realm #46](https://github.com/agentjido/jido_realm/pull/46) |
| 012 | Recover from corrected Agent declarations on reload | [Jido #555](https://github.com/agentjido/jido/pull/555) |
| 013 | Document V3 tool context migration | [jido #549](https://github.com/agentjido/jido/pull/549) |
| 014 | Fix Notion user OAuth page reads | [jido_connect #142](https://github.com/agentjido/jido_connect/pull/142) |
| 015 | Correct the ArborMCP bridge guide | [jido_connect #140](https://github.com/agentjido/jido_connect/pull/140) |
| 016 | Clarify inline Flow function scope | [jido #554](https://github.com/agentjido/jido/pull/554) |
| 020 | Fix inline Flow Action compile ordering | [jido #553](https://github.com/agentjido/jido/pull/553) |
| 021 | Update topology lifecycle guide APIs | [jido #552](https://github.com/agentjido/jido/pull/552) |
| 022 | Update durable wait delivery examples | [jido #551](https://github.com/agentjido/jido/pull/551) |

## Findings

### LAB-EDGE-001 · Realm action file results differ from host file results

- **Package and revision** — `jido_realm` at
  `1650ae2e966f493d815eb23dcce0e4e2dc77247b`.
- **Found in** — Integration 01, `telegram-file-intake`.
- **Reproduction** — Bind a Local file Realm to a Jido agent. In an action,
  call `Jido.Realm.file/5` with `:create`, then `Jido.Realm.file/4` with
  `:read`. Compare the successful result shapes with the `Jido.Realm.Host`
  write and read calls used by the existing file examples.
- **Expected by the caller** — The create returns `:ok` and the read
  returns `{:ok, bytes}`.
- **Observed** — The calls through the agent API return
  `{:ok, %{operation: :create, path: path}}` and
  `{:ok, %{operation: :read, path: path, content: bytes}}`. The initial
  proof passed the create result as an import record and hashed the read
  result as bytes. Both paths failed.
- **Impact and status** — API usability. Review whether the public
  `file/5` documentation should show the successful shapes and link to
  the Host API. The proof passed after it matched the existing contract.
  [Realm API](../../../jido_workspace/jido_realm/lib/jido_realm.ex#L230)
  · [Result construction](../../../jido_workspace/jido_realm/lib/jido_realm/files.ex#L118)
  · [Lab test](../../journey_old/lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/telegram_file_intake_test.exs)

### LAB-EDGE-002 · A route can apply reply fields to state after external writes

- **Package and revision** — `jido` at
  `e2c424df5f811f6ab34f50678e27b3e4f25ea936`.
- **Found in** — Integration 01, `telegram-file-intake`, and Integration 18,
  [reviewed Docs revision](../../journey_old/lib/jido_lab/scenarios/document_work/examples/connect_review_write/README.md).
  R063 also reached the full-state requirement with a partial queue update.
- **Reproduction** — Use an executable route with empty agent state.
  Return a reply-shaped map from the action after an observable write.
  Leave the route's state mapping at its default.
- **Expected by the caller** — The route returns the reply data and
  preserves the empty agent state.
- **Observed** — The default mapping uses the entire output as state.
  The turn failed with `:invalid_state` after the fixture had a file,
  a completed import, and a sent receipt. The Docs draft stage had the
  same failure with `:incomplete_state`. Its partial output omitted a
  required field after the draft and diff writes. In R063 on Jido
  `b9dd510ab80441d69d712f45911a53413933d601`, an explicit
  `state(from: output())` with only `pending` failed this way. The error
  named the three missing queue fields. The proof passed with complete
  state and a separate reply mapping.
- **Impact and status** — Documented default with a late failure for an
  agent that performs external writes. The proof passed with
  `state(:unchanged)`, an explicit `reply`, and a signal source. The Docs
  stage passed after the action returned complete state. Review
  whether the route examples should show the full reply pattern and
  where state validation occurs.
  [Route contract](../../../jido_core/jido/lib/jido/agent.ex#L98)
  · [Lab route](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex)

### LAB-EDGE-003 · An agent snapshot can contain an address the runtime cannot resolve

- **Package and revision** — `jido` at
  `e2c424df5f811f6ab34f50678e27b3e4f25ea936`.
- **Found in** — Integration 02, `ticket-sorter`.
- **Reproduction** — Start a named Jido instance with no `:namespace` and
  start an agent on it. Pass `Jido.AgentServer.snapshot(agent).agent_address`
  to `Jido.resolve_agent(instance, address)` on that instance.
- **Expected by the caller** — Resolve the agent whose address came from
  the snapshot on the same instance.
- **Observed** — The snapshot has an address in `jido.local`. The resolver
  returns `Jido instance does not have a stable namespace`. The first
  ticket correction failed at resolution.
- **Impact and status** — Address-based UI actions need a stable namespace
  even for an agent with in-memory state. The Lab proof uses the documented
  `:namespace` option. Review whether the snapshot contract should explain
  when the default address cannot be resolved.
  [Snapshot address construction](../../../jido_core/jido/lib/jido/agent_server/worker.ex#L791)
  · [Address resolver](../../../jido_core/jido/lib/jido.ex#L423)
  · [Lab proof](../../journey_old/lib/jido_lab/scenarios/support/examples/ticket_sorter/scenario_test.exs)

### LAB-EDGE-004 · Sparse provider apps conflict with pinned Connect core

- **Package and revision** — `jido_connect`, `jido_connect_github`,
  `jido_connect_google`, `jido_connect_gmail`, `jido_connect_zendesk`,
  and `jido_connect_google_calendar` at
  `c8be6972a86cdaee66194b83a11f5e31689abc40`.
- **Found in** — Integrations 03 (GitHub issue digest), 10 (Gmail
  attachment index), 13 (Support queue monitor), and 16 (Calendar
  scheduling bot).
- **Reproduction** — In a standalone Mix app, declare both packages as Git
  dependencies at this ref. Use `sparse: "apps/jido_connect"` and
  `sparse: "apps/jido_connect_github"`, respectively. Run `mix deps.get`.
  To reproduce with Gmail, replace the GitHub dependency with both
  `jido_connect_google` and `jido_connect_gmail` in their sparse app folders.
  For Zendesk, replace the GitHub dependency with `jido_connect_zendesk`.
  For Calendar, use `jido_connect_google` and `jido_connect_google_calendar`.
- **Expected by the caller** — Mix resolves both packages from the same ref
  so the app can run the GitHub provider through the Connect v3 line.
- **Observed** — Mix reports that `jido_connect` has diverged. The GitHub
  app declares its dependency on core as `in_umbrella: true`, which Mix
  resolves to a sibling path. The standalone app declares a sparse Git
  dependency for the same core package. For Gmail, Mix reports divergence
  on both the Connect core and the shared Google package. `mix hex.info`
  returned no package for `jido_connect_github`, `jido_connect_gmail`,
  or `jido_connect_zendesk`. Zendesk has the same divergence on core.
  Calendar has the same divergence on core and the common Google package.
- **Impact and status** — The sparse Git installation fails. The Connect
  README documents a host setup with path dependencies into one umbrella
  checkout. In a temporary host app, that setup compiled all eight required
  provider apps at the original pin and at the workspace revision
  `f10cf3053466013f267f424a1a5dff36b6c18a74`, with the existing workspace
  changes. The Lab uses this setup for the GitHub proof. It does not
  resolve the sparse Git installation failure.
  [Provider Mix project](../../../jido_connect/jido_connect/apps/jido_connect_github/mix.exs)
  · [Connect host setup](../../../jido_connect/jido_connect/README.md#use-a-connector-in-a-host-application)
  · [Lab dependencies](../../mix.exs)

### LAB-EDGE-005 · Harness can log successful cancellation as a transport error

- **Package and revision** — `jido_harness` at
  `d4414bb4cd622b071cb9c8763f2e5ecb2d51f461`.
- **Found in** — Integration 04, `coding-cli-task-runner`.
- **Reproduction** — Run `mix test lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner`.
  The fixture sends progress and waits. The host calls `Jido.Harness.Run.cancel/1`.
- **Expected by the caller** — The run ends in a cancelled state without
  an error report for the requested process stop.
- **Observed** — The run has one `:run_cancelled` event and the provider
  process exits with status zero. The logs can still report
  `ACP transport error` and GenServer termination with
  `{:process_stopped, :cancelled}`.
- **Impact and status** — The cancellation proof passes. Error logs can
  make an operator treat a normal cancellation as an incident. The cause
  is unconfirmed.
  [Lab cancellation test](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner/scenario_test.exs)

### LAB-EDGE-006 · Standalone Discord adapter conflicts with bundled Discord

- **Package and revision** — `jido_chat` at
  `6134155b9ebc91217550eda2ccbd101d178ee7d2` with local Chat Action
  removal changes, and standalone
  `jido_chat_discord` at `dad8f63dd93fc5e702f78c2e06796928487361ef`.
- **Found in** — Rank 9, `eve-discord-agent-template`.
- **Reproduction** — Add the standalone Discord checkout as a path
  dependency to the Lab alongside the current Chat checkout. Run
  `mix deps.get` and `mix deps.compile jido_chat_discord`.
- **Expected by the caller** — The workspace's V3 Discord checkout
  can load with the current workspace Chat checkout.
- **Observed** — Mix reports duplicate `Jido.Chat.Discord` modules.
  It then fails because the standalone actions use `Jido.ChatAction`,
  which does not exist in this Chat checkout.
- **Impact and status** — The current Chat checkout already bundles the
  Discord adapter and transport. The Lab uses them without the standalone
  dependency. The standalone checkout's status and migration path can
  use maintainer review.
  [Bundled adapter](../../../jido_chat/jido_chat/lib/jido_chat/providers/discord/adapter.ex)
  · [Standalone Action](../../../jido_chat/jido_chat_discord/lib/jido_chat_discord/actions/respond_interaction.ex)

### LAB-EDGE-007 · Gmail message metadata omits the attachment reference

- **Package and revision** — `jido_connect_gmail` in the Connect checkout at
  `f10cf3053466013f267f424a1a5dff36b6c18a74`.
- **Found in** — Integration 10, [Gmail attachment index](../../journey_old/lib/jido_lab/scenarios/document_work/examples/gmail_attachment_index/README.md).
- **Reproduction** — Pass a Gmail MIME part with a filename and a
  `body.attachmentId` to `Jido.Connect.Gmail.Normalizer.message/1`.
- **Expected by the caller** — The message metadata contains the reference
  required by `google.gmail.message.attachment.get`. The caller can request
  the bytes through that separate action.
- **Observed** — The returned part contains its part ID, name, MIME type,
  and size. It omits the attachment ID, which is a separate value.
- **Impact and status** — The Lab can fetch and replay known references.
  A host has to supply those references to the importer.
  [MIME summarizer](../../../jido_connect/jido_connect/apps/jido_connect_gmail/lib/jido_connect/gmail/normalizer.ex#L124)
  · [Attachment action](../../../jido_connect/jido_connect/apps/jido_connect_gmail/lib/jido_connect/gmail/actions/read.ex#L280)

### LAB-EDGE-008 · The Mem0 adapter depends on Memory built for Jido V2

- **Package and revision** — `jido_memory_mem0` at
  `9f67595dff778d58d64802b2e8bb84c1eb4eeee1` and `jido_memory` at
  `09e2ddbf0a35ec54349b5c5d4f36ca369ceaa7d7`.
- **Found in** — Rank 27, [Eve Mem0](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_mem0_template/README.md).
- **Reproduction** — In an isolated Mix project, add path dependencies
  to the current Jido Core checkout and the workspace Mem0 checkout.
  Run `mix deps.get`. The Mem0 app loads Memory as a sibling app.
- **Expected by the caller** — A Jido V3 agent can use the Mem0 shim
  through the Memory provider API for an offline proof.
- **Observed** — Mix reports divergent Core dependencies. Memory
  declares `jido ~> 2.4` and `zoi ~> 0.18.11`. The current Core,
  Connect, and Realm checkouts require `zoi ~> 0.19.0`.
- **Impact and status** — The declared dependencies have no compatible
  resolution with the Lab. The Mem0 scenario remains planned.
  [Mem0 dependency](../../../jido_memory/jido_memory_mem0/mix.exs)
  · [Memory dependencies](../../../jido_memory/jido_memory/mix.exs#L64)

### LAB-EDGE-009 · Google Docs batch validation and transport use different operation names

- **Package and revision** — `jido_connect_google_docs` at
  `f10cf3053466013f267f424a1a5dff36b6c18a74`.
- **Found in** — Rank 25, Markdown to Docs. The reviewed Docs revision
  and customer onboarding proofs use a fixture client at this boundary.
- **Reproduction** — Run the batch-update handler with its default client.
  Set `google_req_options` from the `jido_connect_google` application
  to a local Req plug and decode the request body. Send a request with
  `%{"insert_text" => %{"location" => %{"index" => 1}, "text" => "draft"}}`.
  Repeat with `"insertText"` as the operation key.
- **Expected** — An operation that passes validation produces a request
  with the operation name in the Google Docs REST schema.
- **Observed** — `"insert_text"` passes validation and reaches the plug
  as `"insert_text"`. `"insertText"` returns
  `:unsupported_batch_update_operation` before the request reaches the plug.
  The request was captured locally. Google received no calls.
- **Impact and status** — Fixed in [Connect #128](https://github.com/agentjido/jido_connect/pull/128)
  at `be877ed3`. The Lab commits an approved action through the default
  client and checks `insertText`, `deleteContentRange`, and the required
  revision in the local HTTP request. The review example supplies Google's
  `endOfSegmentLocation` field inside the insert payload.
  [Lab Connect checks](../../test/jido_lab/connect_regression_test.exs)
  [Operation validator](../../../jido_connect/jido_connect/apps/jido_connect_google_docs/lib/jido_connect/google/docs/batch_update_request.ex)
  · [Request encoder](../../../jido_connect/jido_connect/apps/jido_connect_google_docs/lib/jido_connect/google/docs/client/documents.ex#L29)
  · [Google Docs REST request schema](https://developers.google.com/workspace/docs/api/reference/rest/v1/documents/request)

### LAB-EDGE-010 · Standalone Browser dependency conflicts with Jido V3

- **Package and revision** — `jido_browser` at
  `a797c0c4e938fb0c87172fb2ab2f0fb4080f6944`.
- **Found in** — Original ranks 34 and 35, browser form filling and
  screenshot QA.
- **Reproduction** — Add path dependencies for the workspace Jido Core
  and Jido Browser checkouts to a new Mix project. Run `mix deps.get`.
- **Expected** — A Jido V3 Lab agent can use Browser to interact with a
  local form and capture a screenshot.
- **Observed** — Mix reports divergent Jido dependencies because Browser
  requires `jido ~> 2.4`. Browser also declares `zoi ~> 0.18.11`.
  The Lab resolves Zoi 0.19.
- **Impact and status** — The original proof used Playwright Chromium.
  Both ranks and their source are archived. Jido V3 now includes opt-in
  browser tools through [Core #526](https://github.com/agentjido/jido/pull/526),
  first merged into `release/v3` and now included in `main`. Use Core for
  browser-assisted search and fetch. Form input and screenshots need a
  separate V3-compatible integration. The dependency conflict above
  describes the archived cases.
  [Core migration PR](https://github.com/agentjido/jido/pull/547)

### LAB-EDGE-011 · A Realm binding accepts a file operation name as a grant

- **Package and revision** — `jido_realm` at
  `1650ae2e966f493d815eb23dcce0e4e2dc77247b`.
- **Found in** — Rank 34, [Browser form and screenshot QA](example-backlog-coverage.md#browser-form-and-screenshot-qa).
- **Reproduction** — Start a Jido agent with a file Realm binding and
  `grants: [:read, :create]`. Call `Realm.file/5` with `:create`
  from an action after recording a successful form POST.
- **Expected by the caller** — Reject an unknown grant when the host
  creates the binding, or identify the required grant when the action
  fails.
- **Observed** — The binding starts. The action returns
  `:permission_denied` after the POST. The action uses `:create`, but the
  grant for that operation is `:write`.
- **Impact and status** — A host can supply a grant that fails only when
  the agent uses it. The Lab passes with the documented `:read` and
  `:write` grants.
  [Binding setup](../../../jido_workspace/jido_realm/lib/jido_realm/plugin.ex#L185)
  · [File operation grants](../../../jido_workspace/jido_realm/lib/jido_realm/files.ex#L8)

### LAB-EDGE-012 · Agent declaration corrections can require a server restart

- **Package and revision** — `jido` 3.0.0-beta.3 at
  `e2c424df5f811f6ab34f50678e27b3e4f25ea936`, with Phoenix 1.8.16.
- **Found in** — Rank 44, [Scheduled news radar](../../journey_old/lib/jido_lab/scenarios/team_communication/news_radar.ex).
  Also affects ranks 46 and 50, [Slack preference memory](../../journey_old/lib/jido_lab/scenarios/team_communication/slack_memory.ex).
- **Reproduction** — With the Lab dev server running, add an inline route
  Action that projects `state(from: output(:state))` while the Action has
  its default output schema. Load the workbench to trigger the expected
  compile error. Add the explicit object `output_schema:` with the
  `:state` and `:reply` fields. Keep the same module and route names.
  Reload the page.
- **Expected** — The next reload compiles the corrected action and uses
  its declared schema to check both projections.
- **Observed** — Phoenix reports that it redefined the generated inline
  Action module. Jido still reports `:unsupported_output_path` for
  `:state`. The corrected file compiles in a new Mix process.
- **Second case** — Load a route with a reply declaration before adding
  `signal_source/1`. Add the source and run the focused tests in a new
  Mix process. Those tests pass. In the existing Phoenix process, the
  reload still reports `:reply_source_required`. Starting the Lab server
  again restores the preference memory workbench and its three checks.
- **Impact and status** — The workbench returns an error until the Lab
  server restarts. After the restart, both guided runs and their
  workbench ExUnit checks pass.
- **Root cause** — Both corrections compile with plain Elixir in the same
  BEAM instance and in a fresh instance. A dependency-free Mix fixture
  reproduced the failure on Elixir 1.19.5 and 1.20.4. After an
  `@after_verify` error, Mix removes the failed BEAM file from disk but
  leaves the failed module loaded. On retry, the verifier reads the old
  module. Unloading that module before the retry made the correction
  pass on Elixir 1.20.4.
- **Upstream fix** — The Elixir compiler now loads the new module when an
  older version is already loaded. The Mix fixture and both Phoenix
  1.8.16 reload fixtures passed on Elixir `main` at `ac4ff07` with OTP 29.
  [Elixir issue #16166](https://github.com/elixir-lang/elixir/issues/16166)
  · [Fix commit](https://github.com/elixir-lang/elixir/commit/1fa2f8cc8a8b2b39427f754045a2a858aa9fb6e3)
- **Stable backport** — The Mix retry, both Phoenix reload cases, and the
  upstream regression test failed on Elixir 1.20.5 with OTP 29. They passed
  with the local `v1.20` backport, along with 57 Mix compiler tests and 77
  compiler and type integration tests. The backport was dropped before
  submission. A Jido-only mitigation could validate declaration-local data
  before the compiler loads the Agent module.
- **Jido mitigation** — Jido #555 merged as `c894207b`. It validates declared
  reply sources and inline Action output paths before it emits the Agent module. Both
  corrections passed in the same Mix and Phoenix processes on Elixir
  1.20.4. Checks for external Actions and Plugins still run after
  compilation. [Jido #555](https://github.com/agentjido/jido/pull/555)
  [Inline Action compiler](../../../jido_core/jido/lib/jido/action/inline/compiler.ex)
  · [Route schema check](../../../jido_core/jido/lib/jido/agent/route.ex)

### LAB-EDGE-013 · The V3 migration guide omits the new location for tool context

- **Package and revision** — `jido` at
  `b9dd510ab80441d69d712f45911a53413933d601`.
- **Found in** — Rank 53, [Python task service](example-backlog-coverage.md#python-task-service).
- **Reproduction** — Take an AI request that supplied
  `tool_context: %{account: "lab"}` in the V2 call options. Pass the
  same key in `TaskAgent.request_signal!(%{input: "Create a task", tool_context: %{account: "lab"}})`
  and submit the signal with `Jido.AgentServer.call/3`.
- **Expected by the caller** — The migration table shows how a host
  supplies request-scoped data to a tool after the move to signals.
- **Observed** — The request helper builds the signal. The turn then
  fails at Flow input validation with `unrecognized key: tool_context`.
  The migration table maps the request call and reply but omits the
  tool-context option.
- **Impact and status** — A caller can migrate the request call and
  lose the documented way to pass host data to tools. The Lab passes
  the service address and request key in the host's
  `Jido.AgentServer.call/3` context. The Action receives those values.
  Review whether the migration guide should show this mapping.
  [V2 tool context](../../../jido_core/jido_ai/lib/jido_ai/agent.ex#L126)
  · [V3 migration table](../../../jido_core/jido/guides/reference/v2-to-v3-migration.md#L464)
  · [V3 tool execution](../../../jido_core/jido/lib/jido/ai/reasoning/react/actions/execute_tool.ex#L38)

### LAB-EDGE-014 · The Notion page handler drops the OAuth access token

- **Package and revision** — `jido_connect_notion` in
  `jido_connect` at `f10cf3053466013f267f424a1a5dff36b6c18a74`.
- **Found in** — Rank 56, [release notes from approved sources](../../journey_old/lib/jido_lab/scenarios/content_publishing/examples/eve_content_agent_template/README.md).
- **Reproduction** — Call `Jido.Connect.invoke/4` with
  `Jido.Connect.Notion`, action `notion.page.get`, and a synthetic
  page ID. Supply an `:oauth2` connection and a lease with
  `:access_token` and an injected `:notion_client`. Have the client
  report if the token argument is `nil`. Repeat with an
  `:internal_token` connection and an `:api_key` lease.
- **Expected** — Both declared profiles pass their credential to the
  client.
- **Observed** — The internal-token call passes its test token. The
  OAuth call reaches the same client with `nil`. The profile declares
  `:access_token`, but the page handler reads `:api_key`. The probe
  made zero network calls.
- **Impact and status** — This blocks the user OAuth path for page reads.
  The internal-token profile passed the same call. The package code
  did not change.
  [OAuth profile](../../../jido_connect/jido_connect/apps/jido_connect_notion/lib/jido_connect/notion.ex#L94)
  · [Page handler](../../../jido_connect/jido_connect/apps/jido_connect_notion/lib/jido_connect/notion/handlers/actions/get_page.ex#L6)

### LAB-EDGE-015 · The MCP bridge guide names the previous ArborMCP version

- **Package and revision** — `jido_connect` at
  `f10cf3053466013f267f424a1a5dff36b6c18a74` on `release/3.0`.
- **Found in** — Rank 59, [MCP task recovery](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/mcp_task_recovery/README.md).
- **Reproduction** — Compare the ArborMCP version in the first paragraph
  of the MCP Client Bridge guide with the exact requirement in the core
  package's `mix.exs` and the Lab lock.
- **Expected** — The guide and dependency requirement identify the
  same version.
- **Observed** — The guide names `2.0.0-rc.6`. The Connect package
  requires `2.0.0-rc.7`, which the Lab lock also resolves.
- **Impact and status** — The guide can lead a reader to use a different
  release when reproducing a bridge behavior. The recovery proof
  passed with the locked version. This is a documentation issue.
  [Bridge guide](../../../jido_connect/jido_connect/apps/jido_connect/guides/mcp_bridge.md#L3)
  · [Dependency declaration](../../../jido_connect/jido_connect/apps/jido_connect/mix.exs#L47)

### LAB-EDGE-016 · Inline route Flow steps cannot see agent-local functions

- **Package and revision** — `jido` at
  `b0e63c543dc78a312cc592d41d7ca0a605b5dd7b`.
- **Found in** — Team Communication, `withdraw-remembered-evidence`.
- **Reproduction** — From the Lab, run `MIX_ENV=test mix run --no-start` with
  `-e` and the following module.

  ```elixir
  defmodule LabInlineFlowScopeRepro do
    use Jido.Agent, name: "lab_inline_flow_scope_repro"

    routes do
      route "probe.run" do
        flow do
          step "compute", [] do
            local_value()
          end

          output result("compute")
        end

        state(:unchanged)
      end
    end

    defp local_value, do: {:ok, %{value: 1}}
  end
  ```

- **Expected** — A step declared in an agent route can call the agent-local
  function, or the route guide states that only qualified calls to public
  functions are available. The inline Action guide shows local calls in a
  module-level Flow.
- **Observed** — Compilation fails with `undefined function local_value/0`
  in `Jido.Flow.Generated.Inline`. An unqualified call that works in a
  module-level Flow fails when its body moves into an agent route Flow.
- **Impact and status** — Improve lexical scope support or document the scope
  difference and show a supported route example. The Lab uses a small inline
  body and passes its focused check.
  [Agent route guide](../../../jido_core/jido/guides/agents/build-agent-routes.livemd)
  · [Inline Action guide](../../../jido_core/jido/guides/flows/inline-actions.md)
  · [Lab test](../../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs)

### LAB-EDGE-017 · Failed Shell cancellation removes the worker monitor

- **Package and revision** — `jido_shell` at
  `d2666d11cd082345b7c2b11328cfc5f6c89c88d5`.
- **Found in** — Coding Agent, `req-llm-cancel-check`.
- **Reproduction** — From the Lab, run `MIX_ENV=test mix run` with `-e` and
  the code below. The test uses a local worker and a backend that rejects
  cancellation.

  ```elixir
  defmodule RejectShellCancel do
    @behaviour Jido.Shell.Backend
    alias Jido.Shell.Backend.Local
    defdelegate init(config), to: Local
    defdelegate execute(state, command, args, opts), to: Local
    defdelegate terminate(state), to: Local
    defdelegate cwd(state), to: Local
    defdelegate cd(state, path), to: Local
    def cancel(_state, _ref), do: {:error, :fixture_cancel_rejected}
  end

  alias Jido.Shell.ShellSessionServer, as: Shell

  {:ok, session} = Shell.start_link(
    session_id: Jido.Id.uuid7(),
    workspace_id: Jido.Id.uuid7(),
    backend: RejectShellCancel
  )

  try do
    {:ok, :accepted} = Shell.run_command(session, "sleep 30")
    {:ok, %{current_command: %{task: worker}}} = Shell.get_state(session)
    monitor = Process.monitor(worker)
    {:error, _} = Shell.cancel(session)
    {:monitors, []} = Process.info(session, :monitors)
    Process.exit(worker, :kill)

    receive do
      {:DOWN, ^monitor, :process, ^worker, :killed} -> :ok
    after
      1_000 -> raise "worker did not exit"
    end

    {:ok, %{current_command: %{task: ^worker}}} = Shell.get_state(session)
    {:error, _} = Shell.run_command(session, "echo retry")
  after
    GenServer.stop(session)
  end
  ```

- **Expected** — When the backend refuses cancellation, the session keeps
  monitoring the current worker. A later worker crash clears the command.
- **Observed** — The server removes the monitor before it calls the backend.
  A rejected cancellation leaves the command in state and removes its monitor.
  The worker then exits without a completion message. The server stays busy.
- **Impact and status** — Fixed in [Shell #83](https://github.com/agentjido/jido_shell/pull/83)
  at `1de8d02`. The Lab checks that a worker crash after a refused
  cancellation clears the command and that the same session runs another command.
  [Shell cancellation](../../../jido_workspace/jido_shell/lib/jido_shell/shell_session_server.ex#L353)
  · [Lab cancellation case](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_cancel_check/scenario_test.exs)

### LAB-EDGE-018 · GitHub issue list drops the first page selector

- **Package and revision** — `jido_connect_github` 0.8.0 from `jido_connect`
  at `1e50d823a27c9a1c94f04f29bd52823feb94cc18`.
- **Found in** — Team Communication, `withdraw-remembered-evidence`.
- **Reproduction** — In a fresh Lab test VM, give a GitHub credential lease
  the built-in `Jido.Connect.GitHub.Client` module without loading it. Verify
  `:code.is_loaded(client) == false`. With a Req Plug that records the query
  and returns JSON `[]`, invoke `github.issue.list` twice with
  `%{repo: "lab/dispatch", page: 2}` using the same lease.
- **Expected** — Both provider requests include `page=2` and both replies
  identify page 2.
- **Observed** — The first provider request omits the page. The reply still
  identifies page 2. The second provider request includes `page=2`.
- **Impact and status** — Fixed in [Connect #129](https://github.com/agentjido/jido_connect/pull/129)
  at `09ae02d9`. The Lab uses an unloaded client in a fresh VM and checks
  the first request and its response metadata. The fixture uses normal
  client loading.
  [Lab Connect checks](../../test/jido_lab/connect_regression_test.exs)
  [Issue list handler](../../../jido_connect/jido_connect/apps/jido_connect_github/lib/jido_connect/github/handlers/actions/list_issues.ex)
  · [Team Communication fixture](../../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario.ex)

### LAB-EDGE-019 · One Jido instance accepts colliding caller turn IDs

- **Package and revision** — `jido` at
  `b0e63c543dc78a312cc592d41d7ca0a605b5dd7b`.
- **Found in** — Workbench trace capture, with two running agents.
- **Reproduction** — In the Lab test environment, start two `Probe` agents
  from `test/jido_lab/run_test.exs` in `Jido.Lab.Runtime`. Call the first
  with `AgentServer.call/3`, `probe.hold`, an explicit `:turn_id` and a
  `context: %{release: gate}`. Have the gate notify the test and block.
  After notification, call the second agent with `probe.read` and a
  different ID as a control. Then call it with the held ID. Release the gate
  and collect the first call. This reproduction uses the raw SDK calls.
- **Expected** — The worker ID includes the agent identity. If the contract
  requires a unique ID per instance, document the scope and reject the
  duplicate before it can affect the running turn.
- **Observed** — The different ID commits. The shared ID returns an accepted
  turn with `status: :failed, error: :already_started`. The held call
  returns an execution error, “Owned Runic Worker stopped.” Separate
  instances with the same ID both commit.
- **Impact and status** — Fixed in [Core #546](https://github.com/agentjido/jido/pull/546)
  at `fd8f4ea4`. The Lab checks that both overlapping turns commit on
  the same instance, return the same caller turn ID, and record their
  own traced action.
  [Call options](../../../jido_core/jido/lib/jido/agent_server.ex)
  · [Worker creation](../../../jido_core/jido/lib/jido/agent_server/worker.ex#L2434)
  · [Lab capture test](../../test/jido_lab/run_test.exs)

### LAB-EDGE-020 · An inline Flow map can compile before its Action target

- **Package and revision** — `jido` at
  `b0e63c543dc78a312cc592d41d7ca0a605b5dd7b`, Elixir 1.20.4.
- **Found in** — Incident Response, the coordinator's Flow map.
- **Reproduction** — Compile two fresh files together with
  `Kernel.ParallelCompiler.compile([agent_file, target_file], return_diagnostics: true)`
  under the Lab test environment. In the first file, use `Jido.Agent`,
  alias `Ordering.Specialist`, and add an inline route Flow with this map.

  ```elixir
  routes do
    signal_source("/ordering")
    route "ordering.run" do
      flow schema: Jido.Joi.object(%{}) do
        map "items",
          collection: [1],
          action: Specialist.Request,
          params: %{item: item()}

        output(%{items: result("items")})
      end

      state(:unchanged)
      reply("ordering.done", from: output())
    end
  end
  ```

  In the target file, define `Ordering.Specialist` with `use Jido.Agent`.
  Then place `Process.sleep(300)` before the definition of the nested
  `Ordering.Specialist.Request` module, which uses `Jido.Action` and returns
  `{:ok, params}`. Use a different namespace for the control run and add
  `require Specialist.Request` to its coordinator.
- **Expected** — The coordinator declares a compile-time dependency on
  the Action and compilation waits for the target.
- **Observed** — The bare target reference fails with
  `unknown Instruction target: Ordering.Specialist.Request`. The explicit
  `require` control compiles. The Lab uses the explicit dependency.
- **Impact and status** — Review dependency tracking for Action modules in
  generated, inline route Flows. Document the ordering requirement if the
  target cannot be registered automatically.
  [Instruction classification](../../../jido_core/jido/lib/jido/instruction.ex#L373)
  · [Lab Flow](../../lib/jido_lab/journeys/incident_response/agent.ex)

### LAB-EDGE-021 · Topology guides reference removed AgentServer functions

- **Package and revision** — `jido` at `b0e63c543dc78a312cc592d41d7ca0a605b5dd7b`.
- **Found in** — Incident Response now declares both specialists in the agent topology.
- **Reproduction** — In the Lab test environment, run:

  ```elixir
  Code.ensure_loaded!(Jido.AgentServer)
  for {name, arity} <- [members: 2, members: 3, children: 1, children: 2, spawn_child: 4,
                       remove_topology_member: 4] do
    IO.inspect({name, arity, function_exported?(Jido.AgentServer, name, arity)})
  end
  ```

- **Expected** — The public functions in the topology and child lifecycle guides are available.
- **Observed** — Only `remove_topology_member/4` is exported.
- **Impact and status** — The examples cannot list or spawn members as written. The
  Lab observes declared children through the instance registry and scoped snapshots.
  The package can update its examples to use the current lifecycle API.
  [Topology guide](../../../jido_core/jido/guides/composition/declare-agent-topology.livemd#L102)
  · [Child lifecycle guide](../../../jido_core/jido/guides/agent-servers/child-agents-and-adoption.md#L107)
  · [Incident fixture](../../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario.ex)

### LAB-EDGE-022 · Durable Flow guides use the removed wait delivery API

- **Package and revision** — `jido` at `b0e63c543dc78a312cc592d41d7ca0a605b5dd7b`.
- **Found in** — The rollout fixture resumes a waiting probe with a matching Signal.
- **Reproduction** — In the Lab test environment, run:

  ```elixir
  Code.ensure_loaded!(Jido.AgentServer)
  for arity <- [3, 4] do
    IO.inspect({arity, function_exported?(Jido.AgentServer, :deliver_wait, arity)})
  end
  ```

- **Expected** — The wait delivery calls in the guides can run with the public API.
- **Observed** — Neither arity is exported. The Lab's
  `Jido.call(instance, address, signal)` completes the original waiting turn
  when the readiness Signal matches.
- **Impact and status** — The guides need a current Signal delivery example.
  [Flow waits](../../../jido_core/jido/guides/flow-runtime/flow-waits.md#L144)
  · [Continuations](../../../jido_core/jido/guides/storage/flow-continuations.md#L169)
  · [Rollout fixture](../../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario.ex)

### LAB-EDGE-023 · Program Realm bindings prevent durable agent turns

- **Package and revisions** — `jido_realm` at
  `e99e5802644fe775ada851f06ab732fbf49d4feb` with `jido` at
  `b0e63c543dc78a312cc592d41d7ca0a605b5dd7b`.
- **Found in** — SDK inference round 4, `req-llm-resume-approval`.
- **Reproduction** — Start `Workspace.start/0` for its memory Realm Session.
  Start a Jido instance with `Jido.Persistence.File` and configure the
  Coding Agent's `:work` binding in `agent_server: [plugin_runtime_options: ...]`
  as `work: [session: workspace.session, grants: [:read, :write]]`. Create
  and activate the Coding Agent at a stable Address. Send `jido.ai.request`
  with `tool_policy: %{review: ["edit"]}` and `PatchFixture` as its inference
  client.
- **Expected** — The SDK can bind a program Realm to a durable agent and
  restore the binding for the same saved turn after restart.
- **Observed** — The turn fails before model inference or file changes.
  Jido reports `:non_portable_term` at
  `[:continuation, :plugin_inputs, Jido.Realm.Plugin, :runtime, :bindings, "work", :target, 1]`.
  Realm supplies the Session PID there. Core rejects it when it checks
  the continuation for portable values.
- **Impact and status** — Confirmed SDK integration gap. The program profile
  accepts a Session PID. It needs a portable binding that the plugin can
  resolve at execution time. File-only deployments can use an absolute
  root path for a portable binding.
  [Coding Agent](../../lib/jido_lab/journeys/coding_agent/agent.ex)
  · [Workspace setup](../../lib/jido_lab/journeys/coding_agent/workspace.ex)

### LAB-EDGE-024 · ReAct tool approval replay loses the saved result

- **Package and revision** — `jido` at `b0e63c543dc78a312cc592d41d7ca0a605b5dd7b`.
- **Found in** — SDK inference round 4, `req-llm-resume-approval`.
- **Reproduction** — Run the scripted ReAct verification with a durable
  Coding Agent and a file-only Realm. Submit a request with review for
  `edit`. Restart the instance while the wait is open and send the matching
  approval with `Jido.call/3`. Call again with the exact approval Signal,
  including its original ID.
- **Expected** — The exact retry returns the saved result, as in the
  [durable wait example](../../../jido_core/jido/examples/13_durable_execution/13_06_durable_wait/README.md#L57).
- **Observed** — The first call commits the original ReAct run. The exact
  retry is admitted as a new turn that fails with `:unmatched_input`. It
  causes zero edits. The final ReAct handoff has a new durable turn ID.
- **Impact and status** — A caller that lost the approval response cannot
  recover it by replaying the original Signal after the ReAct handoff.
  The Lab checks the stable AI request and run IDs and the single edit in
  the committed Thread. The fixture accepts the saved reply if the SDK
  restores the exact replay contract.
  [Scripted tool review test](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_resume_approval/scenario_test.exs)

## Add an item

Use the next `LAB-EDGE-NNN` ID. Include:

- **Package and revision** — Include the lock version or local Git revision.
- **Found in** — Link the backlog item, scenario, or failing test.
- **Reproduction** — Give the smallest command or fixture input that shows
  the behavior. Link existing evidence when available.
- **Expected and observed** — State the contract and the result separately.
  Mark an unverified cause as unconfirmed.
- **Impact and status** — State what the issue blocks or which supported path
  let the proof proceed. Leave the package fix for maintainer review.
