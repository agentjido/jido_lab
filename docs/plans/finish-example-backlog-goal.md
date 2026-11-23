# Finish the Jido Lab example backlog

**Paused. Started 2026-11-22. Scope curated 2026-11-22.**

## Goal text

Finish the curated Jido Lab example backlog. Account for every original
rank (1–108) and every package combination (01–26) in the coverage record.
Use Lab Proof to build and verify each retained integration or behavior.
Use the same runnable scenario for multiple items when its tests prove
their distinct contracts. Track each original rank and integration ID
through to its tested scenario or evidence of equivalent coverage.
Give each retired rank a reason and preserve its earlier proof if available.

Use Jido Lab examples to find sharp edges in Jido and its integration
packages. Record each distinct problem in the sharp-edge backlog with
the package revision, a reproduction, expected and observed behavior,
and impact. Leave package fixes for maintainer review. Use a supported
public path if it preserves the proof. If the problem blocks a proof,
record the blocker and finish independent work.

## Scope and sources

- [Original backlog](agent-example-backlog.md) — ranks 1–108. Include
  the Software Factory brief in the coverage for rank 99 and integration 26.
- [Integration backlog](agent-integration-backlog.md) — combinations 01–26.
  Use each row's source ranks as starting links. An integration satisfies an
  original rank when its tests prove that rank's acceptance condition.
- [Lab Proof](../../.agents/skills/lab-proof/SKILL.md) — entry format,
  model runs, focused tests, and keep, kill, or combine decisions.
- [Sharp-edge backlog](jido-sharp-edge-backlog.md) — open problems and
  evidence for user review.

The Eve outlines that correspond to ranked ideas provide fixture and
acceptance details. Preserve their stable IDs when a matching outline
becomes runnable. Keep lab work local. Leave package code, package fixes,
and external issue filing for a separate request.

## Elixir and Jido scope

Use Elixir for the agent, tools, and runnable fixtures. Use the Jido
packages under test and Elixir fixtures for provider APIs. The Phoenix
workbench displays evidence. Harness examples may run a separate Elixir
process to test ACP. Use Git where the proof checks a real commit or worktree.
Use the Elixir ACP fixture for the release steward and harness comparison.

Retire ranks 30, 31, 34–38, 42, 43, 53, 75, 77, 78, 84–88, 101,
and 102. These ranks require the archived SQL, browser, Electron,
JavaScript chess, Vega, or Python fixtures, or describe browser, desktop,
and game automation outside this scope. The [coverage record](example-backlog-coverage.md)
points to the retired source in Git history. Keep simulations such as logistics and
market allocation when the fixture runs on the BEAM.

## Execution order

1. Confirm the scenario layout migration is complete in the working
   checkout. Rerun the Telegram intake proof in the new layout and link
   original rank 65 if the current checks cover its acceptance condition.
2. Prove the single-integration entries 02–07. Start with UI, Connect,
   and Harness (02–04). Check existing scenarios before adding an entry.
3. Build and verify the two- and three-package entries 08–22. Review 08,
   09, and 19 together. Prove the coding worker, operator console, and
   recovery contracts in 14, 15, and 22 before the factory workflow.
4. Build and verify the complete workflows 23–26. Prove independent
   patch acceptance in 25 before adding the full factory in 26.
5. Work through every uncovered retained rank in order, in batches
   within each of the five backlog groups. Use fixtures at the smallest
   scale that demonstrates the promised result. Keep large, slow, or
   live runs opt-in. Continue an independent batch when an item is blocked.
6. Run the full Lab suite and reconcile the coverage record against both
   backlogs. Check each surviving scenario's guide, source previews,
   default run, and ExUnit verification action.

## Progress and completion

Maintain the [coverage record](example-backlog-coverage.md) throughout execution. Use prefixes
`R001`–`R108` for original ranks and `I01`–`I26` for integration
entries. For each item, record its status, stable scenario ID, exact test
command and result, model mode if applicable, and any sharp-edge IDs.
Multiple items can share a scenario and test suite.

- **Verified** — The scenario runs in the Lab and focused ExUnit checks
  prove the entry's expected result and its applicable failure case.
- **Covered by another entry** — Name the kept scenario and the tests
  that prove this entry's contract. Explain why a separate entry would
  repeat coverage.
- **Blocked** — Give the failing check, the sharp-edge ID when applicable,
  and the condition that would allow work to continue. A blocked item
  remains outstanding.
- **Retired** — Record the curation decision and link any archived proof.

Each runnable scenario needs a README, source preview, default run, and
colocated ExUnit tests. Each proof records what the scripted or live model
did. Deterministic tests decide whether the proof passes. Review each overlap
with **keep, kill, or combine**. Drop a duplicate proposal only when its
contract has equivalent coverage. Keep stable catalog links for retained
scenarios.

The curated plan is complete when all 88 retained ranks and all 26
integration entries have verified coverage, the 20 retired ranks have
a recorded decision, and the full Lab suite passes. The separate
sharp-edge backlog can remain open for maintainer review.
