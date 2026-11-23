---
title: Runnable Lab examples with ExUnit verification
type: implementation-plan
date: 2026-11-22
last_reviewed: 2026-11-22
artifact_contract: kata-plan/v1
artifact_readiness: implementation-ready
domain: software
execution: code
product_contract_source: direct-request
---

# Runnable Lab examples with ExUnit verification

## Goal Capsule

Move the current Lab scenarios into chapter folders. Give each example a
consistent entry point, guide, source preview, and ExUnit verdict. This change
has local authority. The executor stops after the migration and local checks.

## Product Contract

### Summary

Lab readers can browse, run, and verify each existing example.

### Problem Frame

Scenario code, guides, fixtures, and tests live in separate places. A guided run
reports its own status. Readers need a separate ExUnit result.

### Actors

Lab readers use the workbench. Authors use the same tests through Mix.

### Requirements

- R1. Organize examples in unnumbered chapter and example folders under
  `lib/jido_lab/scenarios/`. Require one
  `scenario.ex`, a README, and a focused ExUnit test per runnable example.
- R2. Use `Jido.Lab` for Lab modules and `Jido.Lab.Web` for Phoenix.
- R3. Let readers see the source, read the guide, run the example, and verify it
  through ExUnit. Record the pattern in the applicable agent instructions.
- R4. Review shared services, reuse the common agent lifecycle, and remove
  empty directories. Keep persistence with the scenarios that exercise it.
- R5. Move every catalog outline into an inert scenario folder. Preserve its
  ID, chapter, group, outline, and links.

### Key Flows

A catalog link opens the same example ID. The folder supplies guide, source,
and tests. The scenario module supplies inputs and the guided run. The
verification action runs the folder tests in a separate Mix process.

### Acceptance Examples

Telegram intake retains its recovery tests. The calculator retains its
source links. The support desk retains its interactive session and gains
a direct test command. An ExUnit failure is visible in the workbench.

### Success Criteria

All current runnable IDs resolve. Every runnable entry has a guide and a
test that checks default behavior. The existing Lab suite and the focused
example tests pass.

### Scope Boundaries

The change covers current runnable and planned scenarios. Source archives
keep their manifest. Standalone app scaffolding is deferred.

### Key Decisions

Use the existing run callbacks and ExUnit for the verification verdict.
Keep sorting independent of the folder names and stable example IDs.

### Rejected Alternatives

A new verification callback would give Lab a second test contract.

### Dependencies

Use the Lab's current dependency set and the current workspace checkouts.

### Outstanding Questions

None identified.

### Sources

The current request and discussion, the [Lab README](../../README.md), and
the Core examples folder and Explorer in the sibling Jido checkout.

## Planning Contract

### Product Contract Preservation

Preserve IDs, routes, filters, guided behavior, and interactive views. The
internal module namespace changes. The OTP app name and runtime data paths
stay stable. The Support Desk's saved agent identity includes its module name.

### Current System

The catalog enumerates compiled scenario modules. The scenario behaviour
embeds the source preview. A separate catalog test runs default inputs.
Some examples already have focused fixture tests.

### Target System

Each folder owns its guide, run entry, tests, and scenario-specific source.
An explicit catalog index controls chapter and entry order. A planned
entry uses the same index and folder. It exposes an outline without runtime
callbacks or test controls. The workbench
launches the selected folder's ExUnit tests with a bounded runtime and
output. The child process owns compilation and test startup.

### Key Technical Decisions

- KTD1. Store order and groups in one index. Folder moves and order changes
  preserve IDs. The README supplies the title and guide. This serves R1.
- KTD2. Keep compiled entry modules and embed previews at build time. A
  published build can still show guides and source. This serves R1 and R2.
- KTD3. Use a separate Mix process for workbench verification. Bound the
  wait and keep the guided run and test verdict separate. This serves R3.

### System Boundaries and Change Surface

The Lab Mix project compiles scenario code under `lib/` and includes the
colocated tests. Phoenix
keeps the same URLs. Namespace changes include Lab configuration and tests.
The common Jido runtime owns short-lived agents. Turn Memory retains its
dedicated persistence fixture under the Core chapter. Ash domains remain
scenario-owned. The current storage needs are covered by ETS and the
existing Support Desk store.

### Implementation Units

#### U1. Folder and namespace migration

R1, R2, and R5. No dependencies. Move examples and owned code, add guides, and
update the catalog, paths, and namespace references. Check that all 24 IDs
open and that source and interactive references resolve. Check that all
39 outlines preserve their content and remain inert.

#### U2. ExUnit verification

R1 and R3. Depends on U1. Colocate existing focused tests and add a
default-run assertion for each entry. Add the workbench verification action.
Check completion, failure, and output for a scoped test run.

#### U3. Instructions and regression checks

R3 and R4. Depends on U1 and U2. Consolidate short-lived agent lifecycle
and document the layout and CLI commands in AGENTS.md
and the Lab README. Check the full suite, formatting, and relevant links.

### Work Graph

U1 → U2 → U3.

### Verification Contract

Run in the Lab root.

| Requirement | Check |
| --- | --- |
| R1 | Inventory and catalog tests, plus `mix test lib/jido_lab/scenarios` |
| R2 | Compile and run the Lab suite. Search current code for stale names. |
| R5 | Compare each outline with the original and check the planned routes. |
| R4 | Run the runtime consumers and inspect empty folders after moves. |
| R3 | Workbench LiveView test, a real scoped ExUnit child run, and documentation checks |

### Rollout and Recovery

Restart the local Lab server after the namespace and compile path change.
The Support Desk uses a new saved agent identity. Older snapshots need
an export and import to carry their ticket history forward.

### Risks and Assumptions

The checkout contains local edits. Move those files with their current
contents. Local Mix verification needs source, dependencies, and Mix on PATH.

### Open Planning Decisions

None identified.

### Definition of Done

All 24 runnable IDs have one scenario file, a README, and scoped tests.
All 39 planned IDs have scenario files and readable outlines. The
workbench opens each ID and shows the matching source. The selected ExUnit
process supplies the verification result. The Lab instructions and suite
cover the new contract.

### Planning Sources

The current catalog, behaviour, runner, Mix project, LiveView, and existing
scenario tests.

## Adapter Results

Markdown is the canonical plan. HTML and Beadwork were not requested.
