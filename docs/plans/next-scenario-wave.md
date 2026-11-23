---
title: Next Coding Agent scenarios
status: draft
last-reviewed: 2026-11-23
---

# Next Coding Agent scenarios

Extend the Coding Agent journey from small file changes to repository changes
that can survive review, interruption, and delivery. All cases use the same
primary agent definition and a flat directory under
`lib/jido_lab/journeys/coding_agent/cases/`. The use cases below are groups
for the Workbench catalog.

Each case starts from its own fixture. Send a signal, observe the reply or
effect, and pass verified data to the next signal when the case needs it.
Script inference when it helps drive the tools. The pass condition comes
from Jido behavior such as Realm grants, file revisions, runtime results,
stored state, or captured connector requests.

The tables retain all 17 original ideas. See [keep, combine, or cut](#keep-combine-or-cut)
for the selected cases.

## Starting point

The six [current cases](../../lib/jido_lab/journeys.exs) already cover file
inspection, source citations, a verified edit, stale-write recovery, a
regression test, and read-only patch review. The
[regression case](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_fix_regression_test/README.md)
runs ExUnit from the harness in a child Elixir VM. The next wave can check
what Realm ran, which revision it saw, and which later action can use the
result. The [scenario instructions](../../lib/jido_lab/journeys/AGENTS.md)
define the authoring contract.

## Work across a repository

| Case | Integration under test | Signal sequence and pass condition |
| --- | --- | --- |
| Check a read-only Realm grant | Jido agent runtime and Realm file grants | Read a reference file, then request a write to the same binding. Verify the grant error and confirm the original bytes and revision through the host. |
| Rename a public option across files | Jido agent runtime and Realm revision-checked edits | Locate the definition, callers, and a similarly named option in an unrelated module. Apply the change using the observed revisions. Verify that the definition and callers changed and that the unrelated module stayed intact. |
| Recover from a conflict in a multi-file edit | Realm revision checks and journey recovery | Apply the first file edit. Change a second file through the host before the agent writes it. Observe the conflict, then undo the first edit using its new revision. Verify that the host's edit survives and that no partial candidate is marked ready. |
| Isolate two tasks on the same repository fixture | Jido agent runtime and Realm session bindings | Start two instances of the shared agent with separate Realm sessions. Send interleaved requests for the same relative file path. Verify each reply and revision in its own session, then close one session and confirm that the other can still read. |

## Approve and check a candidate

| Case | Integration under test | Signal sequence and pass condition |
| --- | --- | --- |
| Approve an exact revision | Jido Signal and Realm revision-checked writes | Request an edit for revision A. Advance the file to B and approve A. Verify zero writes. Request and approve the change for B, then replay the approval. Verify one edit and one matching approval record. |
| Run a named check in Realm | Jido Realm and a staged execution runner | Run a fixed regression check on the baseline. Apply the patch, then run the same check on the candidate snapshot. Observe a failing result followed by a passing result, each with its run ID and source revision. |
| Select the checks for a multi-file change | Jido runtime and named Realm checks | Send the observed changed paths to the agent. Verify that it requests the checks for the affected modules and the shared contract. Record the named check IDs from the runner and confirm that each ran on the candidate. |
| Reject a check result from an older revision | Realm run results and the agent's verification route | Start a check on revision A, advance the candidate to B, then admit the passing result for A. Verify that B stays unverified. Run the check on B and confirm that its result can authorize the next step. |
| Keep acceptance tests fixed | Realm snapshot staging and execution | Apply a candidate that changes a test without fixing the defect. Run the acceptance suite from its original revision against the candidate source. Verify that the failure persists. Apply the repair and confirm that the same acceptance suite passes. |

## Recover and clean up

| Case | Integration under test | Signal sequence and pass condition |
| --- | --- | --- |
| Recover a lost check reply | Realm request IDs and run status | Start a check, discard the reply in the fixture, and send the same request ID again. Verify that both requests refer to one run. Send different inputs with that ID and observe a request conflict. |
| Cancel a check and reject its late result | Agent runtime and Realm execution lifecycle | Hold a fixture check at a known point. Cancel it, then deliver a delayed result. Verify that the execution stops and that the delayed result produces zero candidate approvals or artifacts. Confirm that a fresh check can complete. |
| Resume a pending approval after restart | Jido persistence and agent runtime | Record a pending approval, restart the agent, and deliver the decision twice. Read the isolated store and the candidate state to verify the same approval ID, one decision, and one effect. |
| Undo only the agent's change | Realm revision checks and a saved patch | Apply a patch and record the changed lines and revision. Add a separate edit through the host. Request undo. Verify that the agent's change is gone, the host's edit remains, and any earlier check result no longer applies. |

## Review and deliver

| Case | Integration under test | Signal sequence and pass condition |
| --- | --- | --- |
| Update a patch after the base branch advances | Jido runtime, Realm, and a local Git fixture | Prepare a candidate from base A, then advance the base in the fixture. Request an update. Verify the new parent commit, preserved changes on both sides, and new checks on the updated commit. |
| Process review feedback for the right commit | Jido Connect GitHub webhook normalization and Jido Signal | Deliver a review comment for an older candidate, then one for the current commit. Observe the normalized signal and its commit ID. Verify that the old comment produces zero writes and that the current comment produces one scoped change. |
| Publish a draft PR for a verified commit | Jido Connect GitHub and agent runtime | Admit a publication request with a reviewed commit and passing checks. Capture one draft PR request using a fixture transport. Resolve its head ref to the checked commit. Replay the request and verify one create call. |
| Trace an issue through the agent and its tools | Jido Signal and Jido telemetry | Process two interleaved issues. Capture the signal, Realm run, and publication events. Verify that each event chain uses the correct task ID and revision and that each chain has one terminal result. |

## Larger scenario

**Take a seeded issue to a review-ready draft PR.** Use a small local
repository with a caller, an implementation, and an independent acceptance
test. The same agent receives the issue and proposes a patch. It applies
the approved patch, records a candidate commit, and runs the named check
in Realm against that commit's snapshot. A fixture review decision names
the checked commit. The agent publishes through the GitHub connector and
handles a repeated publication signal.

The Workbench should show how each step supplies the next input. The
approval names the base revision and patch ID. The applied patch produces
a candidate commit. The check and review each name that commit, and the
captured draft PR head resolves to it. Run the paths that receive an old
approval or failed check and assert zero create calls. This is one Coding
Agent case that exercises a slice of the
[Software Factory backlog](agent-example-backlog.md#build-first--software-factory).

## Keep, combine, or cut

This keeps nine cases, one addition to an existing case, and the capstone.

### First wave

1. **Approve an exact revision.** Send stale, current, and repeated approval
   signals to the same agent. Verify one file write, caused by the current
   approval. The journey owns the approval policy and Realm checks the file
   revision. [Case guide](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_exact_revision_approval/README.md)
2. **Run a named check in Realm.** Include **Reject a check result from an
   older revision** and **Keep acceptance tests fixed**. Run the same trusted
   suite on the broken baseline, a candidate that only weakens its own test,
   and the repaired source. Record the Realm run ID and checked revision.
   Advance the source and verify that the earlier pass cannot authorize the
   new revision. The staged Docker runner checks that the supplied reference
   matches its current input snapshot. [Case guide](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_named_realm_check/README.md)
3. **Recover from a conflict in a multi-file edit.** Use **Rename a public
   option across files** as the change and **Undo only the agent's change**
   as the recovery step. Use the memory Realm. Verify the successful diff
   and the conflict path, including preservation of the concurrent host edit.
   [Case guide](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_multi_file_conflict/README.md)

Add **Check a read-only Realm grant** as a step in the existing
[patch review case](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_review_patch/README.md).
It already opens a read-only binding. Send a write request through the agent
and check the grant error, file bytes, and revision.

### Second wave

| Case | What it verifies |
| --- | --- |
| [Isolate two tasks on the same repository fixture](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_isolate_tasks/README.md) | Each running agent has its own Realm session. Closing one leaves the other usable. |
| [Recover a lost check reply](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_recover_check_reply/README.md) | The agent reuses one Realm request ID for the same check. The runner starts once. |
| [Cancel a check and reject its late result](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_cancel_check/README.md) | The Shell worker exits, the late result leaves the report absent, and a fresh check passes. |
| [Resume a pending approval after restart](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_resume_approval/README.md) | A fresh agent uses a real local store to restore the pending decision. Two deliveries cause one write. |
| [Process review feedback for the right commit](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_review_commit/README.md) | Jido Connect preserves the review comment's commit ID. The agent acts only on the current commit. |
| [Publish a draft PR for a verified commit](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_publish_draft/README.md) | One captured connector request names a head ref that resolves to the verified commit. Replaying the signal causes no additional create call. |

The [issue-to-draft capstone](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_issue_to_draft/README.md)
correlates the inbound issue, Realm result, review, and captured PR request
by task and revision.

### Cut from this wave

- **Select the checks for a multi-file change.** Check selection is a journey
  rule. A single named check is enough to exercise the Realm boundary.
- **Update a patch after the base branch advances.** The stale approval and
  stale check paths already exercise revision changes. Revisit when there is
  a separate Git provider behavior to verify.
