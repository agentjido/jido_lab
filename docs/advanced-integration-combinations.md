# Advanced SDK integration combinations

These ten proposals appear in the [ranked combination map](integration-journey-map.md#ranked-combinations).
Each uses `jido` and one primary agent definition for its journey. Include
worker definitions in that journey when the use case needs them. Praxis is a
private Lab dependency candidate. Check the package revisions together before
adding a scenario. The Studio variant needs a confirmed Jido V3 source.

Use scripted inference and fixture transports. Keep the SDK handoffs real.
Name each durable record, run ID, revision, and external effect that the
observer will check. For restart cases, keep the fixture provider and the
database outside the Lab runner that stops. When a provider call can take
effect before its reply arrives, include a second run where it fails before
the effect. This checks both recovery paths. Record the journey policy that
decides whether to retry, reconcile, or wait for an operator.

## 1. Recover a factory after a lost publication reply

**Software Delivery** · `jido_chat` + `ash_jido` + `jido_harness` +
`jido_realm` + `jido_connect` + `jidoka_ui` + `jido_praxis`

Submit a fixture issue in Chat. A versioned playbook waits for a UI approval,
runs a fixture ACP worker in a disposable checkout, and hands the committed
patch to an independent reviewer and check runner. The GitHub fixture creates
the draft and withholds its reply. Stop the Lab runner, restart it, and
replay the issue and approval.

**Pass.** The Ash job and persisted Loom run retain their original IDs. The
approval, review, check, and provider draft name the same commit. The agent
resolves the draft through Connect and returns its number to the source
conversation. The fixture contains one draft and the accepted candidate has
one completed check. In the companion run, the first request stops before
creation and recovery creates one draft.

## 2. Escalate a support case after responsibility transfers

**Support Operations** · `jido_chat` + `ash_jido` + `jido_realm` +
`jidoka_ui` + `jido_connect`

Attach evidence to a case and open its approval in the UI. Transfer the case
to a new owner in Ash while the first owner has the view open. Submit the old
UI Intent and replay the old Chat event. Then let the new owner review the
current case and approve it.

**Pass.** The old approvals produce zero provider writes. The live policy
selects the new owner, the accepted approval names the current case revision
and Realm evidence digest, and Connect creates one linked issue. A second
tenant with the same provider user ID receives zero case fields and zero
attachment bytes.

## 3. Reconcile concurrent edits to a reviewed document

**Document Work** · `jido_chat` + `jido_connect` + `jido_realm` +
`ash_jido` + `jidoka_ui`

Import a provider document and store its revision and draft in Realm. A Chat
reviewer supplies one change while a provider user edits another section.
Deliver the change notice after the original UI approval arrives. Build a
fresh candidate from both edits and collect approval for its new digest.

**Pass.** The old draft produces zero successful provider writes. The
accepted write uses the current provider revision and contains both edits.
The Ash review record, Realm draft, and final provider revision agree. A
duplicate notice produces zero additional writes.

## 4. Retract a staged release after a source is revoked

**Content Publishing** · `ash_jido` + `jido_praxis` + `jido_realm` +
`jido_chat` + `jido_connect` + `jidoka_ui`

Approve a release manifest in UI. Submit a first Chat announcement and hold
the second publication step at a Loom wait. Revoke one cited source before
that step starts. The scenario uses a Chat adapter with a supported message
delete operation. Restart the Lab runner after the deletion and before the
agent records it.

**Pass.** The agent reconciles the deletion against the fixture and preserves
the first message ID in the Ash audit record. The second destination gets
zero writes. The resumed playbook records one retraction for the original
manifest digest. In a control run with valid sources, both destinations
receive the approved release.

## 5. Transfer an incident while specialists are still working

**Incident Response** · `jido_praxis` + `ash_jido` + `jido_connect` +
`jido_realm` + `jido_chat` + `jidoka_ui`

Start a versioned incident procedure. Two specialist agents fetch fixture
service evidence in parallel. Transfer the incident at shift change while one
result is delayed. Stop that worker and deliver its result after the new
owner opens the current incident view. Require the new owner to approve the
current evidence before the fixture remediation call.

**Pass.** Ash shows one current owner, and Chat sends one handover receipt.
The obsolete result stays associated with its original evidence revision.
The accepted approval, Realm evidence bundle, and remediation request name
the same incident revision. The obsolete owner and result cause zero
remediation calls.

## 6. Rotate a connector credential with requests in flight

**Agent Operations** · `jido_connect` + `ash_jido` + `jido_praxis` + `jidoka_ui`

Start separate jobs for two tenants that share a provider record ID. Hold the
first tenant's completion callback, advance the clock past its credential
lease expiry, and resume the waiting run with a new lease. Deliver the held
callback and a callback with the other tenant's identity. The fixture carries
the operation ID that the journey uses to correlate results.

**Pass.** Connect rejects a new call with the expired lease before it reaches
the fixture. The agent accepts the completion for the current authorized
operation only. Each tenant retains its own job and receipt. The UI shows
the waiting and completed states for the matching tenant and run.

## 7. Withdraw remembered evidence during an offline conversation

**Team Communication** · `jido_chat` + `jido_memory` + `ash_jido` +
`jido_connect` + `jido_realm` + `jidoka_ui`

Index a fixture document for an authorized thread and stage an evidence copy
in its Realm. Disconnect the UI subscriber and stop the agent. Revoke the
source grant, update the document and remove its indexed entry, then resume
the agent and replay the incoming question. Script a memory lookup in the
first turn after restart.

**Pass.** The memory result, recorded inference input, outbound reply, and
rebuilt view omit the seeded evidence text and links. The stale Realm artifact
is inaccessible through the agent's current grant. A second thread with an
active grant sees its own current evidence once.

## 8. Roll back an agent definition during a staged rollout

**Agent Operations** · `ash_jido` + `jido_praxis` + `jido_realm` + `jidoka_ui` +
`jido_studio` for the V3 operator view

Store two trusted agent definitions in Realm. Approve the new revision and
replace one inactive worker at its stable address. Keep a second worker on
the original version. Run fixed signal probes, including one that exposes a
new route failure. Roll back the changed worker and deliver a completion
from its earlier activation.

**Pass.** Each probe reaches its assigned version. A stale expected
definition causes zero replacements. After rollback the recovered worker
retains its address and resumes the pending job from Ash. The old activation's
late completion leaves the pending job unchanged. The Ash rollout record
and UI identify the approved artifact digest. The Studio variant checks that
operator-visible turns match runtime identity and status.

## 9. Resolve two approved requests for the same capacity

**Planning and Monitoring** · `jido_chat` + `ash_jido` + `jido_connect` +
`jido_praxis` + `jidoka_ui`

Two callers approve the same available fixture slot at the same time. Pause
both procedures before reservation and replay one due signal. Ash applies
the journey's unique reservation rule before Connect sends the booking.
A versioned playbook finds an alternative for the caller who lost the
reservation. The alternative waits for its own approval.

**Pass.** The fixture calendar contains one reservation for the contested
slot. Ash records each decision against its original request ID. The second
reservation uses the alternate slot and its new approval. A repeated timer
signal creates zero additional bookings. Chat sends the two receipts to
their respective conversations.

## 10. Recover a work cell under simultaneous budget and worker failures

**Work Systems** · `jido_praxis` + `ash_jido` + `jido_realm` +
`jido_connect` + `jidoka_ui`

Run a small stockroom simulation on the BEAM. Two workers compete for work
and reserve budget in Ash. Stop one after it records a Realm artifact and
before it completes the Holon inbox entry. Lower the budget while the other
worker holds a pending reservation. Recover the cell and replay the timed
events. Recheck pending reservations against the current budget before
sending a purchase request to the supplier fixture.

**Pass.** The replacement worker finishes the original inbox entry and reuses
its recorded artifact. The budget ledger balances, and a request over the new
limit waits for UI approval. The supplier fixture receives one purchase per
authorized reservation. Two runs of the same event order produce the same
accepted task receipts and final balance.
