# SDK inference coverage

Use scripted inference to check what happens when a model request crosses a
Jido SDK boundary. Keep the existing scenario IDs and signal entry points.
Judge the result from model inputs, tool results, store state, or provider
receipts. Model answer quality is outside this goal.

Implement one case at a time in this order. Run its focused offline test
before starting the next case. Keep live inference opt-in. Use a fixture for
controlled errors, timing, and replay even when a case has a live mode.

At rounds 6, 12, 18, and 24, run `mix test`, `mix format --check-formatted`,
and `git diff --check`. Record the results and lessons in
[SDK inference checkpoints](2026-11-24-sdk-inference-checkpoints.md). Add confirmed SDK defects to the
[Jido sharp-edge backlog](jido-sharp-edge-backlog.md) with the package,
revision, reproduction, expected behavior, and observed effect.

| Round | Case | What the check must prove |
| --- | --- | --- |
| 1 | Withdraw remembered evidence (`withdraw-remembered-evidence`) | Revoke a grant while inference is in progress. A subsequent request has no withdrawn evidence, a held answer cannot disclose it, and the other conversation gets its own source. |
| 2 | Escalate a case from an authorized chat (`escalate-authorized-chat`) | A model tool request in the Chat turn creates one issue across replay. A request outside the grant causes zero provider writes. |
| 3 | ReqLLM verified patch (`req-llm-verified-patch`) | Fail inference after a write. A retry keeps one accepted edit and omits the failed request from later model context. |
| 4 | Resume pending approval after restart (`req-llm-resume-approval`) | Only the matching tool approval resumes the original turn and permits one edit to the approved revision. |
| 5 | Reject a patch that weakens a test (`req-llm-review-patch`) | A model write is denied inside a read-only turn. Overlapping Sessions with reused call IDs retain their own results. |
| 6 | Trace ReqLLM key lookup (`req-llm-trace-lookup`) | Correlate split tool arguments, a tool result, and a dropped stream with the correct request and Thread status. Keep successful live search and read opt-in. |
| 7 | Preserve a concurrent edit (`req-llm-preserve-concurrent-edit`) | Return a stale write conflict to the model. A new read permits a retry that retains both edits. |
| 8 | Recover multi-file edit conflict (`req-llm-multi-file-conflict`) | A concurrent change during a model tool write survives rollback. The result reports the unresolved path. |
| 9 | Isolate two Realm tasks (`req-llm-isolate-tasks`) | Overlapping turns use the same tools and paths in separate Realms. Closing one Realm leaves the other available. |
| 10 | Cancel a check and reject a late result (`req-llm-cancel-check`) | A late passing result cannot settle a replacement turn or a check for a different revision. |
| 11 | Recover a lost check reply (`req-llm-recover-check-reply`) | Retrying the same tool operation gets its original receipt. A changed replay causes zero additional executions. |
| 12 | Fix a failing ReqLLM regression test (`req-llm-fix-regression-test`) | A model requests a host-approved check for the exact edited revision. An unknown check or stale revision causes zero Shell executions. |
| 13 | Escalate a case after ownership transfers (`escalate-transferred-case`) | Reject the former owner's held tool request. The new owner's approval publishes one issue for the current digest. |
| 14 | Transfer an incident while specialists work (`transfer-active-incident`) | A late model-assisted report stays on its original revision. Current reports and the current Realm bundle permit one remediation request. |
| 15 | Reconcile a reviewed document (`reconcile-reviewed-document`) | A typed model edit prepared before a provider change causes zero writes. An exact new plan and approval permit one conditional write. |
| 16 | Take an issue to a review-ready draft (`req-llm-issue-to-draft`) | Carry the model proposal's exact Realm revision and digest through approval, test, review, and publication. |
| 17 | Recover a saved coding job (`recover-saved-coding-job`) | A fresh Harness worker inspects the saved artifact after restart. Jido AI reviews the digest from that turn. A changed artifact is rejected and the accepted artifact produces one draft. |
| 18 | Recover after a lost publication reply (`lost-publication-reply`) | After GitHub creates a draft and its reply is lost, replay finds the original draft and sends one Chat receipt. |
| 19 | Rotate a connector lease (`rotate-connector-lease`) | After expiry, the next tool call uses the renewed lease. The old completion settles only its original tenant and operation. |
| 20 | Roll back a worker definition (`rollback-worker-rollout`) | A late tool result from a retired activation cannot settle a current job. |
| 21 | Resolve two approvals for one slot (`reserve-contested-slot`) | Only the exact approved alternate from Calendar tool results is booked. The old slot and replay cause no extra booking. |
| 22 | Recover a work cell after a budget cut (`recover-stockroom-cell`) | A model proposal based on a quote is checked against the current budget after recovery. The accepted operation charges once. |
| 23 | Retract a staged release (`retract-staged-release`) | A changed model draft or source requires new approval. Retraction targets the original Telegram message. |
| 24 | Recover a Chat attachment import (`recover-chat-attachment`) | Only the bytes with a completed import digest reach the model. Recovery leaves one file and one receipt. |

Keep these six direct-signal baselines in the catalog:

- Inspect ReqLLM source (`req-llm-inspect`)
- Approve an exact revision (`req-llm-exact-revision-approval`)
- Run a named Realm check (`req-llm-named-realm-check`)
- Process review feedback for the correct commit (`req-llm-review-commit`)
- Publish a draft for a verified commit (`req-llm-publish-draft`)
- Resume a playbook from UI approval (`resume-playbook-approval`)
