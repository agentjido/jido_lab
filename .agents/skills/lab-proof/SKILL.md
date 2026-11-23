---
name: lab-proof
description: Turn one proposed Jido package combination into a tested, runnable Jido Lab example. Use when asked to prove an integration, run a real or scripted model through it, add the verified example to the Lab, and decide whether to keep, kill, or combine overlapping examples.
---

# Lab Proof

Take one package combination or backlog entry. Deliver a runnable Lab scenario
with a repeatable integration test suite and a catalog decision. Use the current
Lab checkout. The paths below are relative to its root.

## 1. Define what the example must prove

- Read the Lab [scenario conventions](../../../README.md#add-a-runnable-scenario),
  the [integration backlog](../../../docs/plans/agent-integration-backlog.md),
  and the relevant entry in the
  [original backlog](../../../docs/plans/agent-example-backlog.md). If the idea
  names a plan or existing scenario, start from that entry and keep its stable ID
  when it becomes runnable.
- Inspect the nearest scenarios, their tests, and the package contracts at the
  versions the Lab resolves. Compare the boundary under test and the failure it
  exposes. Reuse an existing scenario when it can teach the new behavior with a
  small additional step or fixture.
- Write the proof as an input, the public path through the packages, the
  expected observable result, and the failure that the example must detect.
  Identify who owns state, files, and external writes where they apply. Check
  that any new dependency constraints compile together before relying on them.

## 2. Build and verify the standalone proof

- Implement the smallest scenario-owned agent and fixture that demonstrate the
  contract. Let the Lab runner and tests start it without Phoenix. Use the same
  implementation for the proof, the tests, and the workbench.
- Run the agent with a real or scripted LLM. For a model-driven example, feed
  the model response through the production inference boundary so the real
  Agent, Signal, tool, and state paths under test execute. For a deterministic
  agent, use the model to review the run evidence against an explicit rubric.
  Keep the rubric tied to observable outcomes.
- Use a scripted model by default. Reuse the `Jido.AI.InferenceClient` pattern
  in `lib/jido_lab/scenarios/agent_operations/turn_memory/workload.ex` for Jido AI turns when applicable.
  Return structured responses and tool requests that exercise the actual
  contract. Keep failure responses in the fixture when they matter. Stub
  external I/O while running the package code that owns the boundary under
  test. Report scripted model behavior as simulated.
- If a live model run is in scope and a configured provider is available, run
  the same fixture through the live path. Use existing Lab inference settings
  when applicable. Record the provider and model, fixture, and outcome. Keep
  credentials and private payloads out of test output and catalog evidence.
  Keep live runs outside the default test suite. If a requested live run is
  blocked, complete the repeatable proof and report the missing live evidence.

## 3. Require focused ExUnit coverage

- Tag repeatable workbench tests with `:lab_verification`. Colocate at least one `*_test.exs` with the scenario. Run the default
  fixture in ExUnit and assert the result the README promises. Drive the normal
  entry point. Assert the final result and the effects at the integration
  boundary, such as a committed record, file digest, scoped request, or UI
  revision. Include a failure or rejection case that would fail if the
  integration were wired incorrectly.
- Where the contract promises restart, replay, approval, or cancellation,
  force that condition and assert the resulting state and side effects. Use
  temporary paths, local service fixtures, and deterministic model responses.
  Release resources even when a test fails. Default tests must run without
  credentials and external provider calls.
- Use deterministic assertions to determine pass or fail. An LLM verdict can
  supplement the test evidence. A scripted verdict proves the review path can
  process that response. A live verdict records the model's assessment.

## 4. Add the proven example to the Lab

- Use an unnumbered `lib/jido_lab/scenarios/<journey>/examples/<entry>/` folder with one
  `scenario.ex`, a `README.md`, scenario-owned source and fixtures, and the
  focused tests. Use `Jido.Lab.Scenario` and a short module name such as
  `Jido.Lab.TelegramFileIntake`. Add a namespace level when it follows the
  folder structure. Put any Phoenix modules under `Jido.Lab.Web`.
- Give `definition/0` a stable ID and short `summary`. Supply package names,
  fixture label, configurable `fields`, and `live_view` as applicable. Describe
  the expected outcome and any run requirements in the README. Use its first
  heading as the scenario title and its body as the guide. Include the run and
  test commands and say which services or models the fixture simulates.
- Add the ID to one use case in [the journey index](../../../lib/jido_lab/journeys.exs).
  Choose the use case by the user goal. Use the entry folder for source previews
  and declare shared files outside the folder with
  `sources:`. Implement a matching planned scenario in its existing
  folder. Remove its planned status and keep its ID.
- Keep the executable example in `setup/1`, `steps/0`, `commands/0`, and
  `close/1`. **Run example** shows the guided evidence. **Verify example**
  reports the verdict from the same ExUnit suite that runs from the CLI and CI.
- Run `mix test lib/jido_lab/scenarios/<journey>/examples/<entry>` and
  `mix test test/jido_lab_web/catalog_workbench_test.exs`.
  Check that the workbench opens the stable ID and shows the README, source,
  and test result.
  Run `mix test` after changes to shared code, dependencies, or multiple
  scenarios. Report an unverified or blocked proof with its failing check.

## 5. Decide keep, kill, or combine

Compare the finished proof with its nearest catalog neighbors. Compare the
agent entry path, package boundary, expected result, and failure coverage.

- **Keep** a separate scenario when it teaches a different contract or needs
  a distinct operator or recovery path. Name the contract it protects.
- **Combine** when an existing scenario can carry the new proof as a step or
  fixture variant and remain easy to run. Preserve each distinct assertion.
  If two catalog entries become one, update dependent links and use the
  existing retired ID mapping in the Lab catalog module where applicable.
- **Kill** a duplicate proposal with no distinct coverage, or identify an
  existing entry for retirement when its successor covers the same contract.
  Check deep links, plan links, source previews, and tests before retiring an
  existing entry. Retire it only when the user's scope allows removal.

Apply a consolidation within the requested example's scope when the focused
and catalog checks still pass. Report broader retirements or merges as
proposals, with the affected IDs and the coverage that must move.

## 6. Record package sharp edges

Record each distinct API, documentation, compatibility, or runtime problem
in the [sharp-edge backlog](../../../docs/plans/jido-sharp-edge-backlog.md).
Search for the same symptom and contract first. Add new evidence or affected
examples to an existing item when they share the same problem.

Record the package revision, backlog or scenario ID, the smallest reproduction
or test, expected and observed results, and what the problem blocks. Mark a
suspected cause as unconfirmed. Leave package fixes, dependency overrides that
hide the problem, and upstream issue filing for a separate user decision. Use
a supported public path if it still proves the same contract. If the sharp
edge prevents the proof, record the blocker and continue independent work.

Close with the scenario ID, package boundary, model mode, test results, the
keep, kill, or combine decision, and applicable sharp-edge IDs. A new runnable
entry requires passing focused and catalog checks. State when an existing
scenario covers a proposal or when a proposal remains blocked.
