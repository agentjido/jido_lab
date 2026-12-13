# SDK integration journey map

A **journey** groups outcomes that one kind of agent must achieve. A **use
case** names an outcome and the Jido SDK interfaces that make it possible. A
**scenario** defines the input, starting state, and observations that decide
whether one path through that use case passes.

Use the [journey index](../lib/jido_lab/journeys.exs) for current Workbench
entries. Use this map to see which contracts they exercise and which contracts
to try next. The [integration backlog](plans/agent-integration-backlog.md)
keeps the standalone example ideas. The
[journey review backlog](plans/2026-11-24-journey-review-backlog.md) preserves
all 69 review proposals and ranks 40 for the next phase. The
[previous journeys](../journey_old/README.md) provide source and tests to
review before bringing back a use case.

## Base packages

Jido Lab is a private SDK integration eval suite. The base set has ten
packages, including private `jido_praxis`. Jido is the common runtime. Select
the other packages for the boundary that each scenario checks.

The source column records the Lab dependency or the local checkout inspected
for this map. Proposed combinations require their own compatibility check.

| Package | Role in the Lab | Source for the first proof |
| --- | --- | --- |
| [`jido`](../../jido_core/jido/README.md) | Validated agent definitions, Actions, Flows, Signals, supervised turns, and checkpoint lifecycle. The consolidated package includes Jido AI, tool dispatch, and the inference client interface. | Lab path dependency. Rank 1 used `3.0.0-beta.3` at `d25532f6`. |
| [`ash_jido`](https://github.com/agentjido/ash_jido/blob/ae6ebdfadad0676ce5047a6b8aa580cd66ad7012/README.md) | Persistence foundation and domain integration. Expose Ash actions to Jido, carry actor and tenant into Ash policy, publish domain events as Signals, and store Jido checkpoints through the Ash persistence adapter. | Lab pins V3 `3.0.0-beta.1` at `ae6ebdf`. Use this source for Lab planning. The separate AshJido checkout declares Jido v2. |
| [`jido_chat`](../../jido_chat/jido_chat/README.md) | Conversation ingress and delivery. Normalize provider events, bind identity and destination, and send replies. Use Chat Runtime when a case needs room state, membership, or message history. | Lab path dependency at `2494006` on the V3 line. |
| [`jido_connect`](../../jido_connect/jido_connect/README.md) | External service actions and events. Resolve a connection and scoped credential lease, invoke the provider, and normalize the result. The host supplies credentials, policy, and storage. | Lab uses paths into one V3 Connect umbrella at `1e50d823`. Choose one provider per focused case. |
| [`jido_harness`](../../jido_connect/jido_harness/README.md) | Run and supervise coding CLI tasks or sessions through ACP. Observe progress, results, cancellation, and process cleanup. The host can store a job and start a new run after a BEAM restart. | Lab pins `3.0.0-rc.1` source at `d4414bb`. Use a fixture ACP process. |
| [`jido_realm`](../../jido_workspace/jido_realm/README.md) | Named agent workspaces with host bindings, file revisions, permission grants, and managed execution. Realm uses Jido VFS and Jido Shell for its file and execution paths. | Lab path dependency at `6240931`. Use a memory backend for file operations and a disposable local checkout when a CLI needs an OS path. |
| [`jidoka_ui`](../../jidoka_ui/README.md) | Project committed agent state into a revisioned UI Region or Surface. Route operator Intents back through a trusted Catalog. | Lab pins Jidoka UI at `9b683654`. Use `Jidoka.UI.SurfaceCatalog` for trusted capabilities. |
| [`jido_studio`](../../jido_devtools/jido_studio/README.md) | Inspect, run, and debug agents from the operator dashboard. Use it to check that the operator sees the correct runtime identity, turn status, and failure. | Candidate. The inspected `1.0.0` checkout at `b5aea45` requires Jido `~> 2.4`. Select and check V3-compatible source before composing it with the Lab. |
| [`jido_memory`](../../jido_memory/jido_memory/README.md) | Declare memory collections and grants. Store and recall facts, decisions, or evidence across turns under the correct scope. | Lab path dependency. Rank 6 verified `2.0.0` at `83927cd` with a scoped ETS collection and durable Ash grants. |
| [`jido_praxis`](../../jido_workflow/jido_praxis/README.md) | Private work-system execution. HTN selects a versioned procedure and Loom executes it and records waits and history. Holon adds an inbox and recovery. VSM supplies coordination when a scenario needs separate roles. | Private Lab workspace dependency. Rank 1 verified `3006b51` with the Lab Core revision and the pinned private Tune dependency. |

Jido V3 provides opt-in browser tools for search and fetch. Use Core for
these cases. Form input and screenshots require a separate V3-compatible
integration. [Core Browser merge](https://github.com/agentjido/jido/pull/526)

### AshJido as the persistence foundation

- **Domain records.** Use Ash resources for durable cases, jobs, approvals,
  and receipts. The journey owns the schema and policies. AshJido exposes
  selected code interfaces as Actions and publishes selected notifications
  as Signals. Check actor and tenant propagation and read the resulting
  record through Ash.
- **Agent checkpoints.** Use a separate private Ash resource for
  `AshJido.Persistence.Adapter`. It implements `Jido.Persistence.Store` and
  persists opaque checkpoint bytes with atomic compare-and-swap. Jido owns
  encoding, identity, revisions, and activation. Use a local database that
  supports the adapter's atomic operations. The release and factory cases
  use SQLite. Use ETS for in-process domain policy checks.
  [Ash persistence guide](https://github.com/agentjido/ash_jido/blob/ae6ebdfadad0676ce5047a6b8aa580cd66ad7012/guides/persistence.md)
- **Other state owners.** Record the storage interface each package uses.
  Chat rooms, Memory collections, and Holon inbox entries have their own
  contracts. A proposed Praxis case can test Loom's
  `Jido.Persistence.Store` adapter with Ash-backed storage. A Holon case
  must name its host-provided inbox store and its retry key.
  [Loom store](../../jido_workflow/jido_praxis/lib/jido_loom/storage/jido_store.ex) ·
  [Holon store](../../jido_workflow/jido_praxis/lib/jido_holon/store.ex)

## Inputs to a combination

1. **Agent definition.** Name the packages and revisions, the agent's state
   schema, routes, Actions, and plugin blocks. Describe what the host binds
   at startup, such as a Realm, connection, store, or worker.
2. **Starting state.** Seed the smallest records, files, grants, and actor
   identities that the case needs. Record the initial revision or ID when
   the SDK must preserve it across calls.
3. **Signal sequence.** Record the Signal type, source, and payload, or the
   provider event that enters through the package's public API. Include the
   correlation ID, actor, or tenant when the contract depends on it. Carry
   actual IDs and revisions returned by earlier steps into later Signals.
4. **Fixture responses and events.** Script inference at
   `Jido.AI.InferenceClient` when the case uses Jido AI. Return a structured
   tool request, fixed text, or a provider error. Use a local transport for
   external services and a fixture process for ACP. Keep the packages at
   the handoff real. Introduce replay, stale input, or a restart at a known
   point when the case exercises it. [Inference fixture](../lib/jido_lab/inference/fixture.ex)
5. **Expected observation.** Name who owns the effect and how ExUnit will
   read it. Use the committed state, Ash record, Realm bytes, captured
   request, run history, or process exit. Include the expected rejection
   and absence of side effects where those are part of the contract.

## Ranked combinations

Each case exercises at least four packages from the base set.
Count `jido` once in every case. The rank reflects the handoffs, event
order, and recovery checks in each case.

Implement and verify these cases in rank order. Finish the fixture checks
for the current case before starting the next one. Keep the Studio operator
view at rank 4 and defer that part until Studio is ready for the Lab.

All 14 base combinations passed in rank order with local fixtures. The
Studio view stays deferred at rank 4. Each scenario guide names the live
service inputs and host bindings to supply for that case. All 14 Workbench
routes ran with their default inputs in LiveView tests.

Run the repeatable checks from the Lab root with `mix test --only lab_verification`.
Provider calls use fixtures in these checks. Live credentials and provider
verification are separate host setup.

| Rank | Journey and case | Packages beyond `jido` | Total | Fixture result |
| ---: | --- | --- | ---: | --- |
| 1 | Software Delivery · [Recover a factory after a lost publication reply](advanced-integration-combinations.md#1-recover-a-factory-after-a-lost-publication-reply) | `jido_chat`, `ash_jido`, `jido_harness`, `jido_realm`, `jido_connect`, `jidoka_ui`, `jido_praxis` | 8 | [Both failure variants passed](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/README.md) |
| 2 | Work Systems · [Recover a work cell after a worker stops and the budget changes](advanced-integration-combinations.md#10-recover-a-work-cell-under-simultaneous-budget-and-worker-failures) | `jido_praxis`, `ash_jido`, `jido_realm`, `jido_connect`, `jidoka_ui` | 6 | [Worker recovery and new budget passed](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/README.md) |
| 3 | Content Publishing · [Retract a staged release after a source is revoked](advanced-integration-combinations.md#4-retract-a-staged-release-after-a-source-is-revoked) | `ash_jido`, `jido_praxis`, `jido_realm`, `jido_chat`, `jido_connect`, `jidoka_ui` | 7 | [Revoked and valid source runs passed](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/README.md) |
| 4 | Agent Operations · [Roll back a worker definition during rollout](advanced-integration-combinations.md#8-roll-back-an-agent-definition-during-a-staged-rollout) | `ash_jido`, `jido_praxis`, `jido_realm`, `jidoka_ui`, `jido_studio` for the V3 operator view | 5–6 | [Rollback passed. Studio deferred](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/README.md) |
| 5 | Incident Response · [Transfer an incident while specialists are working](advanced-integration-combinations.md#5-transfer-an-incident-while-specialists-are-still-working) | `jido_praxis`, `ash_jido`, `jido_connect`, `jido_realm`, `jido_chat`, `jidoka_ui` | 7 | [Handover, late report, and stale approval passed](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/README.md) |
| 6 | Team Communication · [Withdraw remembered evidence while an agent is offline](advanced-integration-combinations.md#7-withdraw-remembered-evidence-during-an-offline-conversation) | `jido_chat`, `jido_memory`, `ash_jido`, `jido_connect`, `jido_realm`, `jidoka_ui` | 7 | [Scoped revocation and replay passed](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/README.md) |
| 7 | Agent Operations · [Rotate a connector credential with requests in flight](advanced-integration-combinations.md#6-rotate-a-connector-credential-with-requests-in-flight) | `jido_connect`, `ash_jido`, `jido_praxis`, `jidoka_ui` | 5 | [Lease expiry and tenant checks passed](../lib/jido_lab/journeys/agent_operations/cases/rotate_connector_lease/README.md) |
| 8 | Planning and Monitoring · [Resolve two approvals for the same slot](advanced-integration-combinations.md#9-resolve-two-approved-requests-for-the-same-capacity) | `jido_chat`, `ash_jido`, `jido_connect`, `jido_praxis`, `jidoka_ui` | 6 | [Contested reservation passed six runs](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/README.md) |
| 9 | Document Work · [Reconcile concurrent edits to a reviewed document](advanced-integration-combinations.md#3-reconcile-concurrent-edits-to-a-reviewed-document) | `jido_chat`, `jido_connect`, `jido_realm`, `ash_jido`, `jidoka_ui` | 6 | [Conditional write and notice replay passed](../lib/jido_lab/journeys/document_work/cases/concurrent_review/README.md) |
| 10 | Support Operations · [Escalate a support case after ownership transfers](advanced-integration-combinations.md#2-escalate-a-support-case-after-responsibility-transfers) | `jido_chat`, `ash_jido`, `jido_realm`, `jidoka_ui`, `jido_connect` | 6 | [Owner and tenant checks passed](../lib/jido_lab/journeys/support_operations/cases/transfer_case/README.md) |
| 11 | Software Delivery · Recover a saved coding job and publish the checked commit. Match the checked, reviewed, and published commit. Replay leaves one draft. | `jido_harness`, `jido_realm`, `ash_jido`, `jido_connect` | 5 | [Artifact recovery and draft replay passed](../lib/jido_lab/journeys/software_delivery/cases/recover_saved_job/README.md) |
| 12 | Work Systems · Resume a playbook from UI approval after restart. The typed approval resumes the same Loom run, and its history contains one completed approval step. | `jido_praxis`, `ash_jido`, `jidoka_ui` | 4 | [Saved wait and approval replay passed](../lib/jido_lab/journeys/work_systems/cases/resume_playbook_approval/README.md) |
| 13 | Document Work · Recover a Chat attachment import. Stop after the Realm write and replay the delivery. One completed Ash import points to one file with the original digest. [Previous intake](../journey_old/lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/README.md) | `jido_chat`, `jido_realm`, `ash_jido` | 4 | [One file, import, and download after replay](../lib/jido_lab/journeys/document_work/cases/recover_attachment/README.md) |
| 14 | Support Operations · Escalate a case from an authorized chat. The same case ID reaches one GitHub issue, and the Ash record links to that issue. Replay produces zero additional issues. [Previous escalation](../journey_old/lib/jido_lab/scenarios/support/examples/ash_case_issue/README.md) | `jido_chat`, `ash_jido`, `jido_connect` | 4 | [One linked issue after Chat replay](../lib/jido_lab/journeys/support_operations/cases/authorized_chat/README.md) |

## Active coverage

### Software Delivery

[Recover draft publication](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/README.md)
replays the terminal Harness event and runs independent Git checks in one
Flow. It checks the same Ash job and Loom run after the agent and SQLite
connection restart. The fixture verifies a single approved commit across the check,
review, and draft, and one reply to the original Telegram message. The
scripted model proposal stays bound to the checked commit after restart. The
failure before creation variant verifies that recovery can create the draft.
The failure after creation variant verifies that recovery reuses the draft
from the first request. Live provider setup is pending.

[Recover a saved coding job](../lib/jido_lab/journeys/software_delivery/cases/recover_saved_job/README.md)
checks the edited bytes before and after a review turn in the same Harness
session. It reopens the staged artifact and Ash row after restart. A changed
digest leaves the candidate head unchanged and produces no provider writes.
A fresh Harness turn inspects the saved file and Jido AI returns the
same digest. The check, review, and draft name the Git commit for the
accepted artifact. Replay leaves one draft.

### Work Systems

[Recover a work cell](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/README.md)
checks a Holon inbox after an interrupted worker writes a Realm artifact.
The replacement uses the same entry and artifact. Each artifact keeps the
model quote's budget revision. An AshJido Action reads the current budget.
The second worker waits for Jidoka UI approval before Connect sends the
second supplier request. Both fixture runs finish with purchases for
40 and 60, with a final balance of zero.

[Resume a playbook from UI approval](../lib/jido_lab/journeys/work_systems/cases/resume_playbook_approval/README.md)
submits the original typed UI action after the agent and SQLite connection
restart. The stored run resolves the same wait and keeps one completed
approval step after replay.

### Content Publishing

[Retract a staged release](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/README.md)
checks the approved Realm draft and its source as separate digests. The revoked
source variant recovers one deletion of the original Telegram message
after restart and sends zero messages to the second destination. The valid
source variant sends the same manifest to both destinations once.

### Agent Operations

[Roll back a worker rollout](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/README.md)
checks that the canary keeps its address through replacement and rollback.
It rejects a stale expected definition and a held tool receipt from the
old activation. The current worker completes the pending Ash job. Separate
checks settle a waiting turn with a matching signal, cancellation, or a
native deadline. The fixture uses ETS for Jido worker state across
activations and SQLite for the Ash record and Loom history.

[Rotate a connector lease](../lib/jido_lab/journeys/agent_operations/cases/rotate_connector_lease/README.md)
checks two jobs with one provider record ID. An expired lease produces zero
new requests. A host credential resolver renews the lease for the approved
tool call's tenant and normalized target. A model call for the other tenant
causes zero resolutions. Only the callback that matches the waiting
tenant and operation changes its Loom run and Ash receipt. Replay leaves
one receipt for that tenant.

### Incident Response

[Transfer an active incident](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/README.md)
checks a handover between two shifts while a specialist report is in
transit. The coordinator declares its two specialists and receives the
model-assisted database report through a topology connection. Ash keeps
the late report and its model request on the original revision. The new
owner's approval matches the Realm bundle and the fixture remediation
request. Replay leaves one remediation request and one Chat receipt.

### Team Communication

[Withdraw remembered evidence](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/README.md)
checks a Telegram answer when its Ash grant changes during scripted Jido AI
inference. The held answer cannot deliver withdrawn evidence. After agent
restart, the revoked scope sends zero records to the model, and the current
Ash grant blocks a direct read of the old Realm copy. The other conversation
sends its own updated title and URL to the model and receives a reply in
Chat. An incomplete provider listing at the read limit leaves both evidence
stores empty.

### Planning and Monitoring

[Resolve two approvals for one slot](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/README.md)
delivers two concurrent due signals to separate agents. Ash reserves the
contested slot once. The other Loom run waits for approval of the exact
alternate returned by the Calendar tool. Replay leaves two Calendar events,
with a receipt for each original Telegram conversation.

### Document Work

[Reconcile a reviewed document](../lib/jido_lab/journeys/document_work/cases/concurrent_review/README.md)
checks that Google Docs rejects the original revision before any successful
write. The model's typed edit uses the current provider revision.
An approval binds the fresh Realm digest and the prepared Connect
action to one conditional write.
The provider's read, the Realm bytes, and the Ash review identify the same
result after replay.

[Recover a Chat attachment import](../lib/jido_lab/journeys/document_work/cases/recover_attachment/README.md)
reopens the Realm and SQLite after the file write. Replay completes the
original Ash import with the same digest, one file, and one download.
Only the verified bytes of the completed import reach inference.
Replay returns the original model receipt.

### Support Operations

[Escalate a case after ownership transfers](../lib/jido_lab/journeys/support_operations/cases/transfer_case/README.md)
checks current Ash authorization for Chat and Jidoka UI. The former owner
and the other tenant get zero case fields or evidence bytes. A held model
tool request loses access when the owner changes. The new
owner's approval binds one linked GitHub issue to the current Realm digest.

[Escalate a case from an authorized chat](../lib/jido_lab/journeys/support_operations/cases/authorized_chat/README.md)
checks the same case ID in a scripted model tool result, the persisted Ash
issue link, and the GitHub request. The tool uses the verified Chat identity.
Replay after restart returns the existing issue. The other Telegram account
and a tool call for another case produce zero writes.

### Coding Agent

The active journey has one [agent](../lib/jido_lab/journeys/coding_agent/agent.ex)
and 16 scenarios across four use cases. The table names the contracts the
cases exercise. GitHub calls use a local transport fixture.

| Use case | SDK boundaries | Evidence in the Lab |
| --- | --- | --- |
| Inspect a repository | Jido signal routes and Jido AI tools → Realm | Search finds the expected paths. The read reply matches a host read. Split stream arguments reach one read call. A stream failure excludes the request from later model context. The source and revisions stay unchanged. [Read signals](../lib/jido_lab/journeys/coding_agent/cases/req_llm_inspect/README.md) · [AI tool path](../lib/jido_lab/journeys/coding_agent/cases/req_llm_trace_lookup/README.md) |
| Make and verify a patch | Jido AI tools, agent routes, and persistence → Realm and Shell | Host reads verify the changed revision and preservation of other edits. Model tool calls exercise stale writes, rollback, isolated Realms, and lost check replies. Shell receipts bind to the model request and source revision. [Verified patch](../lib/jido_lab/journeys/coding_agent/cases/req_llm_verified_patch/README.md) · [Named check](../lib/jido_lab/journeys/coding_agent/cases/req_llm_fix_regression_test/README.md) · [Cancellation](../lib/jido_lab/journeys/coding_agent/cases/req_llm_cancel_check/README.md) · [Restart](../lib/jido_lab/journeys/coding_agent/cases/req_llm_resume_approval/README.md) |
| Review a patch | Jido AI read tools and GitHub review normalization → agent routes and Realm | A read-only binding rejects a write. A caller-owned Session returns its own Thread entries. A stale review leaves the file unchanged. Feedback for the current commit changes the file in Realm. [Review a patch](../lib/jido_lab/journeys/coding_agent/cases/req_llm_review_patch/README.md) · [Review a commit](../lib/jido_lab/journeys/coding_agent/cases/req_llm_review_commit/README.md) |
| Deliver a patch | Agent routes and Realm checks → Jido Connect GitHub | The verified draft head matches the checked and reviewed commit. Failed checks block creation. An unconfirmed head triggers another read of the same draft. Replay leaves one create call. [Issue to Draft](../lib/jido_lab/journeys/coding_agent/cases/req_llm_issue_to_draft/README.md) |

## Completion checks

The [SDK inference coverage plan](plans/2026-11-24-sdk-inference-coverage.md)
lists the cases that add scripted checks at the model boundary. The
[checkpoints](plans/2026-11-24-sdk-inference-checkpoints.md) record the results.

Use the [Lab best practices](jido-implementation-practices.md#best-practices)
when you check a journey.
For each new case, record the ingress, package handoff, ID or revision that
must survive it, and the independent observation that decides the result.
Use fixture responses and controlled event order to reproduce any failure.
Use the trace to explain the result and ExUnit to decide the verdict. Record
package defects in the [sharp-edge backlog](plans/jido-sharp-edge-backlog.md).
Keep provider and credential setup at the run boundary so a future live check
can use the same agent and observations.
The [catalog test](../test/jido_lab/catalog_test.exs) exercises every default
offline Workbench case. The named Realm Docker test runs with `:stress`.
