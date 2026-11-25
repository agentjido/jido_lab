# SDK inference checkpoints

The [coverage plan](2026-11-24-sdk-inference-coverage.md) sets the round order
and the conditions for each check. The
[sharp-edge backlog](jido-sharp-edge-backlog.md) has the SDK defect reports.

## Rounds 1–6

| Round | Focused offline check |
| --- | --- |
| 1 · [Withdraw remembered evidence](../../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/README.md) | 4 passed. An Ash grant change blocks delivery of a held answer. A new Session receives no withdrawn evidence. |
| 2 · [Escalate from an authorized chat](../../lib/jido_lab/journeys/support_operations/cases/authorized_chat/README.md) | 1 passed. The verified Chat identity permits one GitHub issue across replay. The wrong account and the wrong case cause zero writes. |
| 3 · [ReqLLM verified patch](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_verified_patch/README.md) | 3 passed, 1 live test excluded. The retry keeps one edit after inference fails and omits the failed turn from its model context. |
| 4 · [Resume approval after restart](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_resume_approval/README.md) | 2 passed. A different approval leaves the wait open. The matching approval resumes the original request and edits the approved revision once. |
| 5 · [Reject a weakened test](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_review_patch/README.md) | 2 passed. Realm denies the edit. A queued caller Session can reuse the provider call ID without mixing results. |
| 6 · [Trace ReqLLM key lookup](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_trace_lookup/README.md) | 2 passed. ReqLLM assembles split provider arguments. Jido executes one read and records the later simulated stream failure against the same request. |

The first full run reached default deadlines in the queue and stream tests.
The focused tests passed again with explicit deadlines and the same assertions.
The full offline suite passed with 98 tests and 2 exclusions (seed 865409).
`mix format --check-formatted` and `git diff --check` passed.

The durable approval case uses a file-only Realm. A program Realm binding
contains a process ID that Core cannot save
([LAB-EDGE-023](jido-sharp-edge-backlog.md#lab-edge-023--program-realm-bindings-prevent-durable-agent-turns)).
An exact approval replay loses its saved result after a ReAct handoff
([LAB-EDGE-024](jido-sharp-edge-backlog.md#lab-edge-024--react-tool-approval-replay-loses-the-saved-result)).
The test reads the file again to confirm that replay causes no second edit.

The successful lookup can use the configured live model when the Workbench
toggle is on. The stream failure uses a scripted provider response. This group
ran without a live model or a provider account.

## Rounds 7–12

| Round | Focused offline check |
| --- | --- |
| 7 · [Preserve a concurrent edit](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_preserve_concurrent_edit/README.md) | 2 passed. A stale edit returns a conflict to the model. The retry uses a fresh revision and preserves both changes. |
| 8 · [Recover a multi-file conflict](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_multi_file_conflict/README.md) | 2 passed. A second writer changes the definition after the first write. Rollback preserves the new bytes and reports the unresolved definition. |
| 9 · [Isolate two Realm tasks](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_isolate_tasks/README.md) | 2 passed. Two model turns reuse the same path, tools, and call IDs. The second turn finishes after the first Realm closes. |
| 10 · [Cancel a check](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_cancel_check/README.md) | 3 passed. An accepted Shell receipt must match the model request and source revision. Late and mismatched results leave the report absent. |
| 11 · [Recover a lost check reply](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_recover_check_reply/README.md) | 2 passed. Model tool replay after agent replacement returns the original run receipt. A different mode leaves the counter at one. |
| 12 · [Fix a failing regression test](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_fix_regression_test/README.md) | 2 passed. An unknown check and a stale revision cause zero Shell commands. The approved check validates the exact bytes in the edited Realm revision. |

The full offline suite passed with 104 tests and 2 exclusions (seed 409758).
`mix format --check-formatted` and `git diff --check` passed.

The model sends JSON strings. The named check maps the two allowed mode
strings to their fixed Elixir atoms. The original route also accepts the
existing atom inputs. Keep stale results on the check operation that
produced them. Give the model only JSON-compatible tool output.

All six cases used scripted inference. This checkpoint found no additional
confirmed upstream defects.

## Rounds 13–18

| Round | Focused offline check |
| --- | --- |
| 13 · [Escalate after ownership transfers](../../lib/jido_lab/journeys/support_operations/cases/transfer_case/README.md) | 3 passed with the authorized Chat case. The held model tool request from the former owner fails. The new owner approves one issue for the current evidence digest. |
| 14 · [Transfer an active incident](../../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/README.md) | 1 passed. Ash records the late model-assisted report on its original revision. A report for the current revision and its Realm bundle permit one remediation request. |
| 15 · [Reconcile a reviewed document](../../lib/jido_lab/journeys/document_work/cases/concurrent_review/README.md) | 6 passed. The stale conditional request causes zero accepted writes. A fresh typed proposal and exact approval cause one write. |
| 16 · [Take an issue to a review-ready draft](../../lib/jido_lab/journeys/coding_agent/cases/req_llm_issue_to_draft/README.md) | 3 passed. The proposal, applied file, check, Git review, and draft carry the same digest. |
| 17 · [Recover a saved coding job](../../lib/jido_lab/journeys/software_delivery/cases/recover_saved_job/README.md) | 5 passed. After restart, a fresh Harness turn reads the staged artifact. Jido AI returns that turn's digest. The changed artifact leaves the branch unchanged. The checked commit produces one draft. |
| 18 · [Recover after a lost publication reply](../../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/README.md) | 3 passed. Both failure timings use the same saved model proposal after restart. There is one draft and one Telegram reply. |

The full offline suite passed with 105 tests and 2 exclusions (seed 357581).
`mix format --check-formatted` and `git diff --check` passed.

The issue-to-draft case follows the Workbench toggle. The checkpoint used
scripted inference for all six cases. It found no additional confirmed SDK defects.

## Rounds 19–24

| Round | Focused offline check |
| --- | --- |
| 19 · [Rotate a connector lease](../../lib/jido_lab/journeys/agent_operations/cases/rotate_connector_lease/README.md) | 1 passed. A tool call for the wrong tenant causes zero credential resolutions. The original callback settles its own waiting operation. |
| 20 · [Roll back a worker definition](../../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/README.md) | 2 passed. The held probe receipt names the retired activation and leaves the job pending after rollback. The restored worker completes it once. |
| 21 · [Resolve two approvals for one slot](../../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/README.md) | 6 passed. The typed proposal must match the Calendar tool result. The original approval and replay cause no extra booking. |
| 22 · [Recover a work cell after a budget cut](../../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/README.md) | 3 passed. The saved quote retains the original revision. The current budget blocks the second purchase until approval. Each supplier receives one request per reservation. |
| 23 · [Retract a staged release](../../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/README.md) | 6 passed. A change to the draft or source blocks the old approval. Retraction after source revocation targets the saved Telegram message ID. |
| 24 · [Recover a Chat attachment import](../../lib/jido_lab/journeys/document_work/cases/recover_attachment/README.md) | 2 passed. The trace shows one model call for the completed import. Changed bytes and incomplete imports cause zero model calls. Replay returns the saved receipt. |

The first full run reached the default rollback probe deadline under
parallel load. The focused check passed again with explicit admission
and result deadlines and the same assertions.
The full offline suite passed with 107 tests and 2 exclusions (seed 677733).
The opt-in live model and Docker stress checks were excluded.
`mix format --check-formatted`, `git diff --check`, and local link checks passed.

Use trusted actor and operation data when a tool calls a connector.
Carry revisions, digests, and activation IDs into the approval or receipt.
Verify them against the current store or worker before accepting a write.
Use an independent provider journal or store read to check the effect.

All six cases used scripted inference. This checkpoint found no additional
confirmed upstream defects.
