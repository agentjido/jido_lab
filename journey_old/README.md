# Previous Lab journeys

This folder keeps the catalog from checkpoint `97652cf`. It contains 12
runnable journeys with 81 runnable scenarios and 13 planned examples. It
also includes the Source Archives journey with 17 source previews.

The archived files keep their original repository paths below this folder.
Their source, tests, and previews stay outside the active Lab. The [previous
catalog guide](catalog-guide.md) describes the old Workbench and examples.

To bring back an example, copy its journey code and example files to
`lib/jido_lab/scenarios/` and add the scenario to the active journey index.
Check the checkpoint for any dedicated runtime children in
`lib/jido_lab/application.ex` or shared spike paths in `mix.exs` that the
example needs. Use the [active author instructions](../lib/jido_lab/scenarios/AGENTS.md)
when you add it back.
