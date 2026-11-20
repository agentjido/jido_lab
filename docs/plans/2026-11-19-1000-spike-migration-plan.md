---
title: Move the remaining spikes to Jido Lab
type: implementation-plan
date: 2026-11-19
last_reviewed: 2026-11-19
artifact_contract: kata-plan/v1
artifact_readiness: implementation-ready
domain: software
execution: code
product_contract_source: direct-request
---

# Move the remaining spikes to Jido Lab

## Goal Capsule

Move Jarvis, Jido Work, Jido Work System, and Section 9 to Jido Lab. Keep the
full projects available and give each project a runnable example in the Lab.
Keep Kura and its local changes in the spikes repository. Work in the two
local repositories. Complete the move after verification and a recovery check.

## Product Contract

### Summary

Jido Lab is the place to browse, inspect, and run Jido examples. The developer
can still open each migrated project for its complete demo and test suite.

### Problem Frame

The four projects are tracked in the spikes repository. Jido Lab has a local
calculator repair example. Support Desk and Turn Memory already have Lab
scenarios on `main`.

### Actors

The developer browsing, running, or extending examples in the Lab.

### Requirements

- R1. Move the tracked source, tests, assets, and documentation of the four projects.
- R2. Let the developer run a scenario for each project from the shared Lab catalog.
- R3. Clean up the spikes checkout after verification. Preserve Kura, the local
  commit history, and a recovery copy of developer data.

### Key Flows

Find the example in the Lab, set the input, run each step, view evidence,
and open the source. For a full demo, open the migrated project directory
and follow its run instructions.

### Acceptance Examples

- Jarvis accepts a valid Alice proposal and rejects a missing state field.
- Jido Work reads the selected Jido or Tutor skill and its reference. The
  calculator example continues to verify the repair through Jido Shell.
- Jido Work System shows the revision and end branches of a failed review.
- Section 9 accepts an evaluator proposal and denies an evaluator write.

### Success Criteria

All four projects are present and reachable from the Lab catalog. Verification
records the result for their native examples and standalone checks. The old
checkout contains Kura and its index of migrated projects.

### Scope Boundaries

The Lab examples use deterministic fixtures. Local credentials, databases,
and generated dependencies belong to the old checkout recovery copy. Remote
delivery and paid model calls are outside this local migration.

### Key Decisions

Use one Lab catalog and compile shared domain modules in both contexts.
Keep the original apps as separate Mix projects for full demonstrations.

### Rejected Alternatives

Putting every standalone application in the Lab supervision tree would mix
the applications' dependency versions, database lifecycles, and model settings.

### Dependencies

Native scenarios use the Lab's existing dependencies. The full apps use their
own lock files and any local checkouts described in their run instructions.

### Outstanding Questions

None identified for the local migration.

### Sources

The [Lab catalog](../../lib/jido_lab/catalog.ex), the
[scenario contract](../../lib/jido_lab/scenario.ex), and the four project
trees in the local spikes repository.

## Planning Contract

### Product Contract Preservation

Use the current Lab pages and controls for R2. Keep the full project trees for
R1. Use a reversible path move for R3.

### Current System

`JidoLab.Catalog` discovers `JidoLab.Scenarios` modules. `JidoLab.Run` owns
step progress and evidence. Standalone projects currently live one level
below the spikes repository.

### Target System

Lab project directories live under `spikes/` inside the Lab. Their shared
modules support guided scenarios. Packaged skill files live under the Lab's
`priv/` directory so the catalog examples can run from a release.

### Key Technical Decisions

- KTD1. Copy and check tracked files before cleaning the source checkout.
- KTD2. Use explicit shared source directories for modules that can run on
  both dependency sets. Keep each standalone route and test suite intact.
- KTD3. Save the original directories outside the old worktree, including
  private local state, and record their recovery location.

### System Boundaries and Change Surface

| Surface | Current contract | Planned change | Compatibility |
| --- | --- | --- | --- |
| Lab catalog and runner | Discover modules and show step evidence | Add native entries with source previews | Existing routes and inputs stay valid |
| Standalone apps | Own their endpoints, storage, and lock files | Relocate tracked source and update path dependencies | Original entry points remain available |
| Spikes checkout | Holds four project trees and Kura | Remove the verified copies from the working tree | Preserve the current branch and Kura files |

### Implementation Units

#### U1. Import and organize the source

Dependencies: none. Supports R1 and KTD1. Copy tracked files, record their
paths, and update relative references. Compare the destination with Git's
source inventory and record every intentional change.

#### U2. Connect the Lab scenarios

Dependencies: U1. Supports R2 and KTD2. Compile the selected shared modules
in both projects. Add the catalog entries and check their positive and
negative branches with the regular LiveView controls.

#### U3. Update the index and clean the old checkout

Dependencies: U1 and U2 verification. Supports R3 and KTD3. Update both
README files. Move the original directories to a local recovery location.
Check the destination, recovery paths, and Kura state.

### Work Graph

U1 → U2 → U3. Standalone project checks can run alongside the Lab checks
once all shared source paths are in place.

### Verification Contract

- V1 for R1. Compare tracked source and file modes with the original Git
  tree. Inspect the intentional relocation and shared-code changes.
- V2 for R2. Compile the Lab with warnings treated as errors. Run `mix test`
  and exercise the new examples in Chrome. Run each full project's `mix test`
  in an isolated test checkout. Record provider paths separately.
- V3 for R3. Compare the saved Kura file inventory and local changes after the
  move. Check the links and confirm that the recovery copy can be moved back.

### Rollout and Recovery

Verify the Lab and original project coverage before moving the old directories.
Restore a project by moving its original directory back from the recovery
location. Git history also holds the tracked source.

### Risks and Assumptions

Standalone dependency pins can differ from the current workspace checkout.
Use isolated caches for tests and record any incompatibility. Test model
behavior with scripted fixtures.

### Open Planning Decisions

None identified.

### Definition of Done

The import inventory, scenario checks, standalone checks, and recovery check
have recorded results. The old checkout has no working copy of the four
migrated apps. Kura and local Git history still match their preflight state.

### Planning Sources

The [Lab Mix project](../../mix.exs), the catalog and scenario contract linked
above, and the Mix projects, READMEs, and tests in the four original directories.

## Adapter Results

Markdown plan. No other plan format requested.
