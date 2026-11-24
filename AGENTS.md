# Jido Lab instructions

**Jido Lab is an SDK integration eval suite.**

Use this purpose to decide which journeys, use cases, and scenarios belong in
the Lab. Each scenario must name the Jido SDK contract it exercises and the
observable effect that determines its verdict. Run the real Jido packages at
that boundary. Use scripted model responses as test inputs. Judge SDK behavior
such as signal routing, tool dispatch, grants, revisions, recovery, and
connector effects. Leave model answer quality to model evaluations.

Use the [integration journey map](docs/integration-journey-map.md) to find
coverage and gaps. Update the map when you add a use case or change the SDK
coverage of a journey.
Use the [Jido Lab best practices](docs/jido-implementation-practices.md#best-practices)
when you design or review a case. The numbered records provide the checks
that established each practice.

Read the [scenario instructions](lib/jido_lab/journeys/AGENTS.md) before you
add or change a Lab scenario. Preserve IDs when you move a scenario or
change the order of the catalog.

Send inputs as Jido signals to a running agent through its runtime or package
ingress API. Keep fixture setup, cleanup, and independent checks in the
scenario harness.

Use `Jido.Lab` for Lab code and `Jido.Lab.Web` for Phoenix code. Keep shared
code under `lib/jido_lab/` and shared Phoenix code under `lib/jido_lab_web/`.

## Journey code

Use one folder per journey under `lib/jido_lab/journeys/`. Keep one primary
agent in `<journey>/agent.ex`. Keep its tools, routes, shared fixtures, and
workflow code in that journey. Put each scenario directly under
`<journey>/cases/<scenario>/`. Assign Workbench use cases in
[`journeys.exs`](lib/jido_lab/journeys.exs).

Give each run its own agent instance and test data. Move existing examples
into their journey folders as you migrate them. Preserve the scenario IDs,
Workbench routes, and expected outcomes.

See the [journey agent migration plan](docs/plans/journey-agent-migration-plan.md)
for the Support Operations layout and migration order.

## Shared services

Grow the foundation as you migrate scenarios. Start with the helpers that
Lab already has. Extract a helper when two scenarios need the same behavior
or when Lab already owns the resource lifecycle. Put shared code under
`lib/jido_lab/<service>/` in the service namespace.

- Share client setup, fixture transports, reply capture, and cleanup for
  resources the helper creates. Keep business policy and agent definitions
  in the journey. Keep sample data, scripted responses, signal exchanges, and
  assertions with the scenario that uses them.
- Use real local dependencies when they give repeatable results. Use temporary
  files for workspaces, and use SQLite or local PostgreSQL when the scenario
  needs a real database. Use fixtures at boundaries that need controlled
  responses, time, or failures.
- Use `Jido.Lab.Runtime` for normal agents. Use `with_agent/3` for an agent
  that should stop at the end of an operation. Keep a separate instance when
  the example must control persistence, process lifetime, or isolation.
- Use `Jido.Lab.Inference` for the model selected in the Workbench. Use
  [`Jido.Lab.Inference.Fixture`](lib/jido_lab/inference/fixture.ex) when a
  model must drive a repeatable sequence of tool calls. Check the effects
  of the real tools and package integrations.
- Reuse `Jido.Lab.LocalChat` and `Jido.Lab.Workspace` when they supply the
  fixture behavior the example needs.
- Use AshJido as the domain integration and persistence foundation for
  journeys that need Ash records or an Ash-backed Jido store. Keep Ash
  domains, resources, and policies with their journeys. Give Jido
  checkpoints a separate private store resource. Use `Ash.DataLayer.Ets`
  for in-process domain checks. Use a real local database with the adapter's
  atomic operations for durable checkpoint checks. Share database setup
  when scenarios can use the same lifecycle and migrations. Give each
  test isolated data.

### Settings and test modes

- Keep model and inference provider selection in `Jido.Lab.Inference.Settings`.
  Add `Jido.Lab.Settings` when a live check needs a named connection. Use it
  for Lab-wide preferences and connection references. Resolve credentials at
  run startup and keep their values out of settings files and evidence.
- Default tests to offline service fixtures and real local dependencies.
  Put checks that call an external provider behind the `:live` tag. Select
  online mode explicitly for each run and resolve only its declared
  connections. Report a missing connection as **Not configured**. Keep
  `:stress` independent of the service mode.

See the [shared service foundation plan](docs/plans/2026-11-23-0719-shared-service-foundation-plan.md)
for the first extraction and the rules for adding a live check.

Run the focused scenario tests after an example change. Run `mix test` and
`mix format --check-formatted` after a change to shared code. Remove empty
directories left by file moves.
