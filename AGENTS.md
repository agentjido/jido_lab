# Jido Lab instructions

Read the [scenario instructions](lib/jido_lab/scenarios/AGENTS.md) before you
add or change a Lab scenario. Preserve IDs when you move a scenario or
change the order of the catalog.

Make a running Jido agent the entry point for runnable examples. Deliver the
example inputs as Jido signals through the agent runtime or its package
ingress API. Keep fixture setup, cleanup, and independent checks in the
scenario harness.

Use `Jido.Lab` for Lab code and `Jido.Lab.Web` for Phoenix code. Keep shared
code under `lib/jido_lab/` and shared Phoenix code under `lib/jido_lab_web/`.

## Journey code

Use one code folder and one primary agent implementation per journey. Keep
the journey agent, its routes, domain records, and workflow code in that
folder. Give each scenario its own folder under the journey’s `examples/`.
Each scenario defines the signals it sends and the outcomes it
checks. Use cases group scenarios in the journey index.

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
- Use `Jido.Lab.Inference` for the model selected in the workbench. Use the
  scenario's deterministic model fixture in ExUnit.
- Reuse `Jido.Lab.LocalChat` and `Jido.Lab.Workspace` when they supply the
  fixture behavior the example needs.
- Keep Ash domains and resources with the journeys that own them. Use
  `Ash.DataLayer.Ets` for repeatable checks that only need in-process data.
  Use separate storage for a scenario that demonstrates persistence across
  BEAM restarts. Add a shared SQLite Repo when actual scenarios can share
  its lifecycle and migrations. Give each test isolated data.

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
