---
title: Show the first support journey in Jido Lab
type: implementation-plan
date: 2026-11-22
last_reviewed: 2026-11-22
artifact_contract: kata-plan/v1
artifact_readiness: implementation-ready
domain: software
execution: code
product_contract_source: direct-request
---

# Show the first support journey in Jido Lab

## Goal Capsule

Add **Support operations** as the first journey in the Phoenix workbench. Use three existing runnable scenarios. Start with **Look up a support case in Telegram**, then add the FAQ reply and engineering handoff examples. The Lab implementer needs local-write authority for the future change. Stop when readers can find, run, and verify all three scenarios through the new navigation.

## Product Contract

### Summary

A reader can browse from a user goal to an agent use case to a runnable Jido scenario. Each view answers a different question. A Journey describes the user's goal. A Use Case describes what an agent does. A Scenario shows what happens with a specific fixture.

### Problem Frame

The current catalog groups examples by chapter. Support examples appear in several chapters. A reader must infer which examples answer a support question and which send a case to engineering.

### Actors

A Lab reader explores the examples and checks the results. The scenarios represent a Telegram user who asks for help and a support operator who escalates a case.

### Requirements

- **R1.** Show one journey, two use cases, and three existing runnable scenarios in the workbench.
- **R2.** Give each scenario its existing Run, Guide, Source, and Verify views. Show evidence from the fixture run and use ExUnit for the verification verdict.
- **R3.** Keep existing scenario IDs, URLs, and package search available during the migration.

### Key Flows

| Journey | Use case | Existing scenario | Evidence the Lab can show |
| --- | --- | --- | --- |
| Support operations | Answer a support question in Telegram | [Look up a support case](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_case_lookup/README.md) · `telegram-case-lookup` | The case owner sees the subject and status. A second account receives a generic reply in its own chat. |
| Support operations | Answer a support question in Telegram | [Answer a help desk FAQ](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_faq_bot/README.md) · `telegram-faq-bot` | The Chat plugin replies to the original message. Repeating the same update sends no second reply. |
| Support operations | Send an escalated case to engineering | [Open a GitHub issue from an Ash case](../../journey_old/lib/jido_lab/scenarios/support/examples/ash_case_issue/README.md) · `ash-case-issue` | The eligible case creates one fixture issue. Ash stores the issue number. A replacement agent reuses the link when it receives the same notification. |

### Acceptance Examples

A reader opens **Journeys → Support operations → Answer a support question in Telegram → Telegram case lookup**. The run shows the owner and second account outcomes. **Verify** runs the case lookup tests.

A reader opens the engineering use case and inspects the issue number, the recorded create count, and the replay result. A search for `jido_connect ash_jido` in the existing catalog can also find that scenario.

### Success Criteria

All three scenario entries open from the hierarchy and from their existing URLs. Their fixture evidence and ExUnit results are visible at the scenario level. The reader can go back to the use case or journey and return to the scenario within the same workbench session.

### Scope Boundaries

The first change covers navigation, descriptions, and a few evidence rows from existing runs. Each scenario uses its own fixture and lifecycle. The approved support-ticket flow from the prototype is future implementation work. A composed journey run, live service calls, release packaging, and catalog-wide migration are outside this slice.

### Key Decisions

Start with **Telegram case lookup**. Its allowed and denied replies show a clear difference that a reader can observe. Add the FAQ example beside it to show two scenarios in one use case. Add the engineering handoff to test a second use case and a fixture write across packages.

### Rejected Alternatives

A directory migration would affect source previews, test paths, and catalog rules before the UI can demonstrate any benefit. The first slice uses catalog references to the existing folders.

### Dependencies

Use the Lab's current Mix project, workbench, local fixtures, and tagged ExUnit tests.

### Outstanding Questions

None block the first slice.

### Sources

- [Lab workbench guide](../../README.md)
- [Scenario authoring rules](../../lib/jido_lab/scenarios/AGENTS.md)
- [Current journey index](../../journey_old/lib/jido_lab/journeys.exs)

## Planning Contract

### Product Contract Preservation

This plan introduces a navigation path to existing scenarios. The scenario contracts and stable IDs remain the source for what each example proves.

### Current System

`Jido.Lab.Catalog` resolves scenario IDs and searches scenario titles, summaries, and package names. `Jido.Lab.Web.LabLive` owns the workbench, open scenario sessions, and verification results by ID. The Verify action runs the selected scenario's tagged tests in a separate Mix process. [Catalog](../../lib/jido_lab/catalog.ex) · [LabLive](../../lib/jido_lab_web/live/lab_live.ex) · [Verification](../../lib/jido_lab/verification.ex)

Case lookup uses the Telegram adapter, host fixture identity mapping, and an Ash read policy through a generated AshJido action. The FAQ example uses the Chat plugin. The engineering example delivers an AshJido notification to the Support agent. The agent invokes Connect and records the link in Ash. The replay check starts after the first write and link have succeeded. [Support agent](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) · [Engineering handoff](../../journey_old/lib/jido_lab/scenarios/support/examples/ash_case_issue/scenario.ex)

### Target System

Add **Journeys** to the existing workbench navigation. Open `/journeys/support` for the user goal and list of use cases. Open `/journeys/support/answer-in-telegram` or `/journeys/support/escalate-to-engineering` for the agent workflow and scenario cards. Each card opens its current `/workbench/:id` URL. At the scenario level, show links to the journey and use case above the existing tabs. Unknown journey and use case URLs show a recovery link to the support journey.

In the Journey view, use the user's goal and outcomes. In the Use Case view, show the package responsible for each step and what to expect from each fixture. In the Scenario view, show the values the fixture recorded. A **Runnable** label describes availability. Only the Verify view reports the ExUnit result.

### Key Technical Decisions

- **KTD1.** Add one small journey index in Lab code. Store journey and use case titles, descriptions, use case workflow steps, and ordered scenario IDs. Resolve titles, packages, runnable status, guides, and test paths from the existing catalog. Give each selected scenario one use case in this slice. Check that every reference resolves to a runnable scenario. Applies to R1 and R3.
- **KTD2.** Add journey and use case actions to the current `LabLive` and reuse the workbench shell. Use LiveView patches for in-session navigation so the current scenario session and verification results can be restored by ID. Keep catalog filtering on the existing catalog routes. Applies to R1 through R3.
- **KTD3.** Reuse the current Evidence pane and Verify action. Add the observed chat IDs and reply target or issue create count to the appropriate guided run. Keep the result of a guided run distinct from the result of ExUnit. Applies to R2.

### System Boundaries and Change Surface

| Surface | Planned change |
| --- | --- |
| Lab catalog | Add a journey index that references the existing catalog. The chapter index continues to own scenario order and identity in the catalog. |
| Workbench | Add parent views in the existing router, LiveView, and shell. Add links to those views in the headers of the three selected scenarios. |
| Scenario evidence | Add fields from existing fixture results in the three entry modules. Their agents, provider fixtures, and package dependencies keep their current interfaces. |
| Documentation | Add the new entry point to the Lab README. Keep scenario guides and test instructions in their current folders. |

### Implementation Units

#### U1. Follow a journey to a runnable case lookup

R1–R3. No dependency. Add the support journey, the Telegram use case, and the case lookup reference. Add the two parent views and connect them to the existing scenario workbench. Show the two destination chat IDs from the captured Telegram replies. Add a LiveView check for navigation, run evidence, and return to the same open scenario. Check that Verify runs the case lookup tests and that the original scenario links still resolve.

#### U2. Add the FAQ and engineering handoff

R1–R3. Depends on U1, which supplies the navigation and index. Add the FAQ to the Telegram use case and the Ash case example to the engineering use case. Show the recorded reply-to message ID for the FAQ and the actual provider create count for the handoff. Check that each link opens the correct scenario with its own evidence and verification result. Document the Journeys entry point in the Lab README.

### Work Graph

U1 → U2. U1 is the first complete path through all three levels. U2 checks that the same structure supports several scenarios in a use case and several use cases in a journey.

### Verification Contract

From the Lab root, run the focused scenario checks before the UI change to record the baseline. Repeat them after the evidence changes.

```sh
mix test lib/jido_lab/scenarios/support/examples/telegram_case_lookup lib/jido_lab/scenarios/support/examples/telegram_faq_bot lib/jido_lab/scenarios/support/examples/ash_case_issue --only lab_verification
mix test test/jido_lab_web/workbench_live_test.exs test/jido_lab_web/catalog_workbench_test.exs
mix format --check-formatted
mix test
```

| Requirement | Check |
| --- | --- |
| R1 | Follow the new links from the workbench. Check two use cases and three valid scenario destinations, plus a recovery link for an unknown parent. |
| R2 | Run the three fixtures and inspect the recorded destinations, reply target, and create count. Verify that the ExUnit verdict belongs to the selected scenario. Navigate away and back within the session to check that the result is restored. |
| R3 | Open existing `/workbench/:id` and `/scenarios/:id` links. Check catalog package search and run the existing catalog, source preview, and workbench tests. |

### Rollout and Recovery

Keep the existing catalog and direct links available when the Journeys entry appears. If the added navigation fails its checks, revert the journey index and workbench changes. There is no data or package release migration.

### Risks and Assumptions

The Lab checkout has existing local changes. Record the baseline on the checkout selected for implementation before editing shared workbench code. This plan uses source evidence. The fixture runs and ExUnit checks still need execution. Replay after a saved issue link does not cover a failure between the provider write and the Ash update.

### Open Planning Decisions

The Lab maintainer can decide which journey to add next after observing how readers use this one. The existing calendar scheduling scenario is a candidate for a journey about reviewed actions.

### Definition of Done

A reader can find all three real examples in the new hierarchy, run each example, see its fixture evidence, and verify the example with ExUnit. The focused and full Lab checks pass. Existing catalog links, search, and scenario sessions pass their regression checks.

### Planning Sources

- [Earlier scenario layout plan](2026-11-22-1322-scenario-layout-plan.md)
- [Case lookup tests](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_case_lookup/scenario_test.exs)
- [FAQ tests](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_faq_bot/scenario_test.exs)
- [Engineering handoff test](../../journey_old/lib/jido_lab/scenarios/support/examples/ash_case_issue/scenario_test.exs)
- [Catalog and verification tests](../../journey_old/test/jido_lab_web/catalog_workbench_test.exs)

## Adapter Results

Markdown is the canonical plan.
