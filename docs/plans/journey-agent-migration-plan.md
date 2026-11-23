# Journey agent migration

## Target

A journey owns one agent implementation and its supporting code. Scenarios
demonstrate that agent by sending signals and checking replies, state, or
effects. Use cases group scenarios in the Workbench. Workbench IDs and
scenario test selection stay stable during a move.

Each run starts its own agent instance and loads its own data. When a run
shows a handoff across routes, keep the same agent and record for the steps
that need continuity. The Support lookup-to-escalation example uses this
pattern. [Support example](../../journey_old/lib/jido_lab/scenarios/support/examples/lookup_to_escalation/scenario.ex)

## Support Operations layout

```text
lib/jido_lab/scenarios/support/
  agent.ex                         # Jido.Lab.SupportDesk.CustomerAgent
  cases/                           # Ash case record and escalation fixture
  desk/                            # Durable desk runtime and ticket tools
  examples/
    telegram_case_lookup/
      scenario.ex
      scenario_test.exs
      README.md
    telegram_faq_bot/
      scenario.ex
      scenario_test.exs
      README.md
    ash_case_issue/
      scenario.ex
      scenario_test.exs
      README.md
    lookup_to_escalation/             # Both routes operate on the same case
    ...                              # Triage, queue, and handoff scenarios
```

The agent keeps the original Support Desk module name so durable tickets can
load with the same agent identity.

Split route handlers or resources into files when their size warrants it.
The journey owns those files and any shared domain fixture data. A scenario
owns the inputs, seeded state, and assertions specific to that example.
Service code such as Telegram reply capture belongs in the Lab foundation.
See the [shared service foundation plan](2026-11-23-0719-shared-service-foundation-plan.md).

Each scenario declares the same journey module in `primary_agent` and lists
`../../agent.ex` in `sources:`. It can focus the relevant route in Source and
link to supporting journey files. The existing catalog discovers a scenario
by its module and ID, and the scenario macro accepts shared source paths.
Keep the journey as the first folder below `scenarios/`. This fits the
existing discovery and test layout. [Scenario macro](../../lib/jido_lab/scenario.ex)
· [Journey index](../../journey_old/lib/jido_lab/journeys.exs)

## Support migration

1. **Telegram FAQ and case lookup.** Land the shared Telegram fixture
   extraction first. Move both scenarios under `support/` and give them one
   agent definition. Use the real Telegram adapter and Chat plugin ingress.
   Preserve the FAQ replay check, the lookup access checks, and the reply
   destination checks. Keep the lookup exchanges in `SignalStep`. Use the
   same form for each FAQ exchange that has a reply, plus an independent
   check that duplicates and unrelated updates send no reply.
2. **Engineering escalation.** Add the escalation signal route to the Support
   agent. Move the case record and issue link into the journey-owned case
   model. Keep the GitHub connector and the replay check. Use a fresh case
   in each existing example. Add an end-to-end example when lookup and
   escalation can act on the same fixture case in one run.
3. **Triage and handoff.** Move ticket sorter, queue monitor, duplicate issue
   finder, web support, and phone handoff to the same journey. Add their
   entry routes to the Support agent and move supporting behavior into
   journey modules. Keep the live views and package ingress paths working.
   Migrate a use case at a time and check its original signal outcomes
   before removing the scenario-owned agent code.
4. **Repeat by journey.** Use the Support layout to migrate the next journey.
   Keep the journey index as the source of scenario membership. Move
   service helpers into the foundation only when reuse is clear.

## Verification

- Run each migrated scenario folder with Mix. Run the journey folder to
  check all migrated cases together.
- Run the workbench and catalog tests. Check the old scenario URLs, the
  journey agent in Source, and the selected scenario's Test action.
- Run the default suite and `mix format --check-formatted` after changes
  to shared code.
- A journey migration is complete when its runnable scenarios resolve to
  the same primary agent module, repeat runs isolate their data, and each
  original expected outcome passes.
