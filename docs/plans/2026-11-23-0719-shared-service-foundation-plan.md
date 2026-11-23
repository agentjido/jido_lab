---
title: Jido Lab shared service foundation
type: implementation-plan
date: 2026-11-23
last_reviewed: 2026-11-23
artifact_contract: kata-plan/v1
artifact_readiness: implementation-ready
domain: software
execution: code
product_contract_source: direct-request
---

# Jido Lab shared service foundation

## Goal Capsule

- **Objective** Give Lab authors a small, working pattern for sharing service fixtures.
- **Means** Extract the Telegram fixture already used by five scenarios and document the rules for adding the next service.
- **Authority** This plan assumes a Lab maintainer will authorize local implementation separately.
- **Stop conditions** Stop after the Telegram extraction, author guidance, and local checks pass.
- **Next executor** Lab maintainer or coding agent with local implementation authority.

## Product Contract

### Summary

Keep Lab scenarios centered on signals into running agents. Share service code when existing scenarios can use the same implementation. Use real local dependencies where they give repeatable results.

The [journey agent migration](journey-agent-migration-plan.md) defines where
agents and business policy live as examples move. This plan covers the service
fixture used by those agents.

### Problem Frame

The Lab provides one Telegram fixture for the FAQ bot, case lookup, notes, invoice approval, and the Eve commerce template. Lab has a separate inference settings store and a repeatable ExUnit path. Authors need a clear place for shared service code and a small contract for future live checks.

### Actors

Lab authors add scenarios and fixtures. Lab readers run signal exchanges and their ExUnit checks through the Workbench or Mix.

### Requirements

- **R1** Put the existing shared Telegram transport and delivery helpers under the Chat service namespace. Preserve all five scenarios, their IDs, and their observable behavior.
- **R2** Explain what belongs in shared code and what belongs in a scenario. Prefer real local files, processes, and databases where practical.
- **R3** Keep `Jido.Lab.Settings` and `Jido.Lab.Inference.Settings` as separate ownership boundaries. Define an offline default and an explicit online choice for a future check with a real provider.

### Key Flows

For Telegram case lookup, the fixture builds an update. The Telegram adapter normalizes it. The Chat plugin admits the signal to the running agent. The fixture captures the outgoing reply. The Workbench and ExUnit check the declared chat ID and text.

### Acceptance Examples

- The case owner receives the case details. The other account receives the generic reply in its own chat.
- The FAQ bot still rejects an out-of-scope chat. The notes scenario still isolates the two accounts.
- An author can decide where to put a scripted model response or a temporary database by following the Lab instructions.

### Success Criteria

All five fixture consumers use the shared fixture. Their source links resolve and their default checks pass. The written guidance identifies the settings owners and the trigger for adding a live check.

### Scope Boundaries

The first implementation covers the shared Telegram fixture and author guidance. Build connection settings and online test execution with the first live consumer. Build further service helpers when a scenario needs them. This plan assumes an isolated provider account for any later live work.

### Key Decisions

Use a per-run service mode. Keep inference model selection in its current settings module. Use service-specific modules and retain scenario-owned inputs, policy, and expected outcomes.

### Rejected Alternatives

A common provider registry would need to model unrelated client contracts before Lab has consumers for it. Extract concrete services as their contracts become clear.

### Dependencies

The first implementation uses the existing Lab dependencies, Telegram fixture, and ExUnit runner.

### Outstanding Questions

The first slice has enough information to start. The Lab maintainer will select the first live operation and test account when that slice enters scope.

### Sources

- [Lab instructions](../../AGENTS.md)
- [Scenario instructions](../../lib/jido_lab/scenarios/AGENTS.md)
- [Lab README](../../README.md)

## Planning Contract

### Product Contract Preservation

Product Contract unchanged. It records the request for a small foundation and separate settings modules.

### Current System

- `Jido.Lab.Inference.Settings` validates and saves the active inference mode and model. It has its own supervised process and settings file. [Inference settings](../../lib/jido_lab/inference/settings.ex)
- ExUnit excludes `:live` and `:stress` by default. Workbench verification launches a separate Mix process for the selected scenario with `--only lab_verification`. [Test configuration](../../test/test_helper.exs) · [Verification runner](../../lib/jido_lab/verification.ex)
- The FAQ bot, case lookup, notes, invoice approval, and the Eve commerce template import the shared Telegram fixture. The fixture registers a run-specific observer, builds updates, and captures replies by delivery ID. Case lookup already uses `SignalStep` to check the actual exchange. [Fixture](../../lib/jido_lab/chat/telegram/fixture.ex) · [Case lookup](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_case_lookup/scenario.ex) · [Notes assistant](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/telegram_notes_assistant/scenario.ex) · [Invoice approval](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval/linked_approval.ex) · [Eve commerce](../../journey_old/lib/jido_lab/scenarios/commerce/examples/eve_commerce_platform_template/fixture.ex)

### Target System

The first usable skeleton is `Jido.Lab.Chat.Telegram.Fixture`, the existing runtime and signal step, and author guidance that explains how to extend them. Place new shared service code under `lib/jido_lab/<service>/`.

| Owner | Responsibility |
| --- | --- |
| Shared service module | Connection setup, reusable transport or client fixtures, reply capture, and resource cleanup for the resources it creates |
| Journey folder | Agent definition, routes, business policy, and shared domain records |
| Scenario folder | Sample records, scripted responses, signal inputs, expected effects, and checks |
| `Jido.Lab.Settings` | Future Lab-wide preferences and named connection references. Add the module when a live check first consumes a named connection. Start with application configuration. |
| `Jido.Lab.Inference.Settings` | Existing model, provider mode, validation, and saved selection |
| Run or ExUnit check | Fixed service mode and resolved connections for that execution |

### Key Technical Decisions

- **KTD1** Extract only the Telegram fixture code in use today. Preserve its update shape, delivery IDs, and process cleanup. Keep Telegram normalization and plugin ingress in the scenario flow. This proves reuse with five consumers. Applies to R1 and U1.
- **KTD2** Default to real local implementations for deterministic dependencies. Add a fixture where the boundary needs a controlled external response, a clock, or fault injection. Share a helper when at least two scenarios use the same contract or when Lab already owns that resource lifecycle. Applies to R2 and U2.
- **KTD3** Give each settings module its own subject. Keep the existing inference storage. A future `Jido.Lab.Settings` starts as a small accessor for named connections and Lab-wide preferences. Add storage only when a preference needs editing and persistence. Applies to R3 and U2.
- **KTD4** Treat online as an explicit test selection. A future Workbench Test action selects the matching ExUnit tag when the scenario has a live check. CLI users can select `--only live` for the scenario. The runner receives the mode as an option and resolves the named connection once at startup. Report a missing connection as **Not configured**. Keep `:stress` as a separate test tag. Applies to R3 and U2.

### System Boundaries and Change Surface

| Service | Default approach | Add shared code when |
| --- | --- | --- |
| Chat | Real adapter and plugin with a local or fixture transport | A second scenario uses the transport or reply capture. Telegram already meets this condition. |
| Inference | Existing Inference API and scenario-owned scripts | Multiple scenarios need the same response or streaming mechanics. Keep the script data with the example. |
| Connect and OAuth | Real connector against a local HTTP service. Add a local token endpoint when testing refresh or scope. | More than one example needs the same token or transport behavior. Resolve live credentials from references and keep values out of evidence and settings files. |
| Workspace and browser | Temporary files, real Realm, VFS and Shell, and a local site for browser tests | Setup and cleanup repeat across examples. Extend the existing [Workspace helper](../../lib/jido_lab/workspace.ex). |
| Persistence and memory | Ash ETS for in-process data. Use SQLite or local PostgreSQL when the selected backend supports it. Reopen the same store to check restart recovery. | Examples can share database setup and cleanup. Keep schema, migrations, and sample data with their owner. |
| MCP, Harness, clock, and telemetry | Local protocol server or scripted child process, an injected clock, and a local telemetry collector | A scenario needs control over an effect and another can use the same helper. |

For a future live check, the service module resolves credentials and validates the named test destination before it opens the client. Use a test account with the required permissions. Log the connection name and outcome. Use the current signal path where the live protocol permits it. Live provider variability can require different assertions from the scripted fixture.

### Implementation Units

#### U1 · Share the Telegram fixture

- **Outcome** FAQ, case lookup, notes, invoice approval, and the Eve commerce template use `Jido.Lab.Chat.Telegram.Fixture`.
- **Requirements and dependencies** R1. No prerequisite unit.
- **Affected surfaces** The scenario-owned fixture, imports and plugin transport declarations in the five consumers, and their `sources:` declarations where needed.
- **Direction** Move the existing implementation and update all callers together. Keep each scenario's agent, fixture inputs, and assertions in place. Point Source at the shared module and preserve the preview name.
- **Verification and completion** The focused tests for the five folders and the Workbench source check pass. Search for the old module name and confirm all runnable callers use the new owner.

#### U2 · Document fixture ownership and service modes

- **Outcome** An author can add a scenario or decide when to share a capability using the Lab instructions.
- **Requirements and dependencies** R2 and R3. U1 supplies a concrete shared fixture for the instructions to reference.
- **Affected surfaces** Lab `AGENTS.md` and the existing shared runtime section of the Lab README.
- **Direction** Use the ownership and migration guidance in Lab `AGENTS.md`. After U1, link to the shared Telegram module from that guidance and the README. Keep the two settings owners and the rule that the online Workbench option arrives with a live check.
- **Verification and completion** Instructions link to the shared Telegram module. The command examples match the existing runner. Two settings owners and the per-run mode rule are clear.

### Work Graph

Start with U1. U2 follows it and completes integration. A future live check can add `Jido.Lab.Settings` and mode selection together with its first consumer. The provider operation and credentials for that slice need a separate decision.

### Verification Contract

Run these commands from the Lab root during implementation.

```sh
mix test lib/jido_lab/scenarios/support/examples/telegram_faq_bot lib/jido_lab/scenarios/support/examples/telegram_case_lookup lib/jido_lab/scenarios/team_communication/examples/telegram_notes_assistant lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval lib/jido_lab/scenarios/commerce/examples/eve_commerce_platform_template test/jido_lab_web/workbench_live_test.exs test/jido_lab_web/catalog_workbench_test.exs
mix format --check-formatted
mix test
git diff --check
```

| Requirement | Unit | Evidence |
| --- | --- | --- |
| R1 | U1 | Existing Telegram reply, denial, isolation, incorrect-chat, invoice approval, and commerce checks pass. Workbench opens the shared fixture from Source. |
| R2 | U2 | Author guidance places a case record in the scenario, Telegram transport in Chat, and temporary files in the real Workspace implementation. |
| R3 | U2 | Guidance assigns saved model selection to Inference Settings and connection references to Lab Settings. The default test path still selects offline fixtures. |

### Rollout and Recovery

Move the shared fixture and its five consumers in one change. They are internal Lab modules. To revert the move, restore the fixture and its callers together. Preserve the current saved inference file and catalog IDs.

### Risks and Assumptions

Source embeds declared fixture files at compile time. A stale path can break compilation even when the Elixir aliases compile. Check all five Source lists and update the Workbench assertion for the new editor link. Keep fixture observers isolated by run so parallel tests do not collect another run's replies.

### Open Planning Decisions

Deferred to the first live slice. The Lab maintainer chooses the provider, test destination, and operation. The first implementation uses the existing offline verification path.

### Definition of Done

U1 and U2 are complete. Focused tests, the full default suite, and formatting pass. The five scenarios retain their signal paths and source links. Authors have a short rule for expanding the foundation and a clear ownership boundary for both settings modules.

### Planning Sources

- [Signal step runner](../../lib/jido_lab/signal_step.ex)
- [Case lookup checks](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_case_lookup/scenario_test.exs)
- [Workbench checks](../../journey_old/test/jido_lab_web/workbench_live_test.exs)

## Adapter Results

Markdown is the canonical plan. HTML and Beadwork are outside the requested outputs.
