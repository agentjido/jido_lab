---
name: kata-lab-agent-design
description: Design or refine runnable Jido Lab agents using the current Jido V3 APIs. Use for agent and route design, inline Action and Flow decisions, state and effect boundaries, and review of existing Lab examples.
---

# Jido Lab agent design

Read the [Lab instructions](../../../AGENTS.md), the
[scenario instructions](../../../lib/jido_lab/journeys/AGENTS.md), and the
target scenario's code, guide, and tests. Check the Jido APIs that the Lab
resolves. Follow the user goal in the [journey index](../../../lib/jido_lab/journeys.exs).
Keep the stable scenario ID and its public Signal types. Keep the public
payload shape when you add validation. Use the separate
[Lab proof skill](../lab-proof/SKILL.md) when the user asks to prove a new
package integration.

## Design the agent

1. **Start with one inline Action for one route.** Give it a Joi input schema
   for fields the caller supplies. Read validated fields from the Action input.
   Preserve a package-owned Signal envelope and validate the fields this route
   consumes. Use `as:` for routes that application code calls. Use a named
   Action when multiple callers share it, a tool or extension uses it, or its
   identity is part of the contract. Run named Actions through a route, Flow,
   or `Jido.Exec` to keep validation and telemetry active.
2. **Use a Flow for explicit steps and dependencies.** Keep steps inline
   when the Flow owns them. Declare the Flow output. Add an output schema
   when another step or caller relies on that output contract.
3. **Keep state portable.** Put requested work in input and domain data in
   Agent state. Supply runtime services, fixture handles, and credential
   leases through trusted execution context. Keep raw credentials out of
   Signals, persisted data, UI output, and telemetry. Use an Agent Address
   when the agent must remain reachable after its process changes. Use
   `Jido.Lab.Runtime.with_agent/3` for short-lived Lab agents.
4. **Make the commit boundary clear.** Return complete candidate state when
   it changes. Declare when a route leaves state unchanged. Use a Directive
   and its handler for writes that must follow a state commit. Bind an
   approval to the authorized actor and reviewed revision. Use a stable
   operation key for retried writes and correlate later result Signals. Test
   the case where the provider writes successfully and the reply is lost
   when the example promises recovery.
5. **Give the model limited work and tools.** Use code for authorization,
   allowed state transitions, and validation of model-selected plans before
   effects. Set limits on model calls, tool rounds, retries, and elapsed time
   as applicable. In offline tests replace the inference client or external
   service with a deterministic fixture and use the same public execution path.

## Verify the example

- Use the normal Signal, API, or UI entry point. Inspect the Turn status and
  assert the actual reply, committed state, and promised file, record, or
  receipt. Use fixtures and bounded synchronization. Keep private snapshots
  in the test or host and give UI callers a public projection.
- Test the failure that matters to the scenario. For input validation or an
  invalid transition, check that the state and revision do not advance. For
  rejection or replay, check the count and contents of external writes. For
  a cross-package handoff, pass a distinct value through the real boundary
  and assert where it arrives.
- Run the focused ExUnit tests with `--only lab_verification` for the Lab
  verdict. Run `mix format --check-formatted` and the full Lab suite for work
  across several scenarios. Report any check that could not run.

## Examples to read first

- [Request and Reply](../../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/request_reply/scenario.ex)
  shows a typed inline Action and a correlated reply.
- [Ticket Sorter](../../../journey_old/lib/jido_lab/scenarios/support/agent.ex)
  validates a UI intent at the route and updates domain state.
- [Telegram file intake](../../../journey_old/lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/README.md)
  recovers a delivery and checks the retained file and receipt.
- [Support Desk chat](../../../journey_old/lib/jido_lab/scenarios/support/examples/support_chat/support_desk_live_test.exs)
  exercises the model path, explicit ticket controls, and restart.
