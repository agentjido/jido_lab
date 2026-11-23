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

## Shared services

- Use `Jido.Lab.Runtime` for normal agents. Use `with_agent/3` for an agent
  that should stop at the end of an operation. Keep a separate instance when
  the example must control persistence, process lifetime, or isolation.
- Use `Jido.Lab.Inference` for the model selected in the workbench. Use the
  scenario's deterministic model fixture in ExUnit.
- Reuse `Jido.Lab.LocalChat` and `Jido.Lab.Workspace` when they supply the
  fixture behavior the example needs.
- Keep Ash domains and resources with the scenarios that own them. Use
  `Ash.DataLayer.Ets` for repeatable checks that only need in-process data.
  Use separate storage for a scenario that demonstrates persistence across
  BEAM restarts. Add a shared SQLite Repo when actual scenarios can share
  its lifecycle and migrations. Give each test isolated data.

Run the focused scenario tests after an example change. Run `mix test` and
`mix format --check-formatted` after a change to shared code. Remove empty
directories left by file moves.
