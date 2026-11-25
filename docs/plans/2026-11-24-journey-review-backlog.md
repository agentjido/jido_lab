# Jido Lab journey review backlog

This backlog preserves all 69 proposals from the review of the Lab at
`3c0b617`. **Review #** is the original proposal number. **Rank** is the
order of the 40 selected proposals. Both tables describe proposed work.

The selection favors work that lets an operator see several agents act,
make a decision, or change course while a run is in progress. It also retains
checks for incorrect writes, lost receipts, and failed recovery. A large use
case can use several proposals. Keep the focused checks for the SDK
contracts that decide its result.

Use real Jido package entry points, scripted inference, and local service
fixtures. Start each case with a Signal or a provider event. Check the final
effect in the package or store that owns it. See the
[journey map](../integration-journey-map.md) and
[scenario instructions](../../lib/jido_lab/journeys/AGENTS.md).

## Selected 40

| Rank | Review # | Proposal | Evidence |
| ---: | ---: | --- | --- |
| 1 | 58 | Hand a Coding Agent candidate to Software Delivery | The receiving agent checks, reviews, and publishes the commit for the exact Realm revision it received. The provider draft confirms that commit. |
| 2 | 59 | Escalate a support case into Incident Response | The Incident agent receives the approved evidence digest, assigns specialists, opens one incident, and returns its ID to the original conversation. |
| 3 | 60 | Raise an incident from monitoring | Duplicate and late sensor samples produce one incident per episode. The next shift receives current evidence and the original incident ID. |
| 4 | 57 | Onboard a customer from a changed CRM order | Connect and Realm stage the checklist. UI binds approval to the current order revision. Chat sends one handoff to the assigned team. |
| 5 | 62 | Keep short work moving under mixed load | Hold slow Connect operations while other agents do short Chat and Realm work. Measure latency, queue bounds, terminal outcomes, and cleanup. |
| 6 | 63 | Change a Praxis procedure while work is pending | A saved Loom run retains version one or follows a declared migration. New work selects version two after restart. |
| 7 | 6 | Escalate through a scripted model tool call | Jido AI matches the tool result to its original call. AshJido and Connect produce one issue for the authorized case and zero for a different tenant. |
| 8 | 15 | Recover a declared topology after VM loss | Reopen Core's saved topology, recover the intended child bindings, and observe the pending report at the receiving agent with its original revision. |
| 9 | 67 | Move an agent between two local nodes | The host selects the owner before Core activates on the replacement node. Verify the same address and work ID, the restored revision, and one external effect. |
| 10 | 69 | Export an interleaved run through Core's OpenTelemetry mapping | A host-configured local exporter shows each turn and tool in its trace. Application spans link provider receipts to those turns. Verify that protected fields stay outside the export. |
| 11 | 5 | Cold-start a waiting playbook | A fresh VM opens the SQLite store. The original UI action settles the same Loom run and wait once. |
| 12 | 9 | Race approval, cancellation, and deadline | Controlled event orders produce one terminal receipt and the effect count for the winning outcome. |
| 13 | 24 | Project approval UI from committed state | Two browser interactions arrive out of order. The older interaction yields zero effects, and the region shows the current saved revision. |
| 14 | 21 | Rotate a lease during an in-flight request | Hold the default Connect client at the transport across expiry. A new request uses the renewed lease. The held completion resolves its original operation. |
| 15 | 12 | Withdraw managed Chat membership during queued delivery | A removed member receives zero private messages. A current member receives the control message. |
| 16 | 38 | Inspect model input after a Memory grant changes | The Jido AI input contains only permitted fields and records. Check the current grant again before a queued reply leaves. |
| 17 | 8 | Race two Realm writers on one revision | One write succeeds and one returns a typed conflict. An independent read matches the winning bytes. |
| 18 | 1 | Recover a support issue after a lost create reply | After a restart, Ash links the original issue or records an unresolved outcome until it can confirm the issue. The fixture records one create. |
| 19 | 13 | Transfer an incident after remediation is accepted | Reconcile the original operation against its original revision. The new owner resumes without a second queue entry. |
| 20 | 3 | Recover a supplier receipt after acceptance | Stop a Holon cell before receipt storage. Reopen the inbox and observe one supplier request, one charge, and the original reservation ID. |
| 21 | 4 | Recover a notification after the draft is saved | After Chat accepts the message and loses the reply, recover the original message or expose uncertain delivery. The provider retains one draft. |
| 22 | 10 | Recover an indeterminate checkpoint write | Drop the store reply before and after applying a write. A new Core activation reads the actual revision. The uncertain commit produces zero post-commit effects. |
| 23 | 28 | Conflict during multi-file rollback | A host edit changes the first path before the second path conflicts. Realm preserves the host edit, reports the unresolved path, and leaves the candidate unpublished. |
| 24 | 30 | Crash an ACP worker during a partial write | Harness closes the fixture worker, the approved workspace recovers, and the job has zero accepted artifacts or commits. |
| 25 | 31 | Resume Harness observation from a saved cursor | Reconnect after a partial page. Observe ordered progress and one terminal event. Exercise the result for an expired cursor. |
| 26 | 36 | Move a Git ref during draft publication | Advance the fixture head between preflight and confirmation. The job remains unresolved until the checked commit and provider head agree. |
| 27 | 33 | Retry an AI turn after one tool writes | Fail inference after a Realm tool writes. Resubmit the operation and verify one revision change and the expected Thread outcome. |
| 28 | 34 | Request a denied write from inside a model loop | The original turn receives a typed denial. A host read confirms the original Realm bytes and revision. |
| 29 | 19 | Replay a Signal Bus consumer after a lost acknowledgement | Stop after the Ash write and before cursor acknowledgement. The consumer receives the event again, keeps one business record, and advances the cursor. |
| 30 | 20 | Recover a due booking after downtime | Use Core's Timer delivery boundary and a local host adapter. Apply the declared missed-run policy. An old schedule revision produces zero bookings. |
| 31 | 40 | Handle duplicate and out-of-order provider webhooks | Feed a logical update under two delivery IDs, then an older revision. Connect and the agent produce one current state transition. |
| 32 | 49 | Settle an incident with a missing specialist | Hold one worker beyond the deadline. Verify the declared partial-evidence decision, accepted report set, and treatment of the late result. |
| 33 | 50 | Overlap two incidents with reused external IDs | Interleaved reports and approvals produce one evidence digest, queue receipt, and Chat reply for each correct incident. |
| 34 | 51 | Race multiple work cells for the same budget | Independent workers compete for one saved budget revision. Spending stays within the limit. Each request has a funded reservation. |
| 35 | 16 | Restart with an approved Docs plan pending | Reopen the prepared Connect action. A substitute with matching bytes and revision gets zero writes. The original target gets one conditional write. |
| 36 | 27 | Resolve an uncertain release announcement | A correlated provider receipt or operator confirmation settles one destination. A mismatched receipt leaves the release pending. |
| 37 | 2 | Find an approved release beyond page one | Connect finds the release on a later page. In a second run, an incomplete read leaves the announcement in place. |
| 38 | 7 | Let the booking agent send its receipts | Two Chat completions match their own Calendar event, room, and original message. Replay produces zero additional sends. |
| 39 | 39 | Hand off a conversation across adapters | Two Chat adapters use colliding external IDs. History and replies follow the verified account, room, and thread binding. |
| 40 | 61 | Rebuild an operator audit after restart | Reconstruct the actor, revision, effect, refusal, and receipt from durable records. Verify that protected values stay outside the export. |

## Remaining 29

| Review # | Proposal | Evidence |
| ---: | --- | --- |
| 11 | Bind factory recovery to its approved destination | A substituted Connect repository, account, or head binding gets zero requests. The original target resolves the job. |
| 14 | Upgrade a checkpoint with a live wait | The incompatible update receives a safe refusal. After settlement, the upgrade preserves the state and terminal receipt. |
| 17 | Make a support Chat replay exercise publication | First delivery creates an issue and sends a receipt. Exact replay retains the link. Changed content under the same delivery ID produces zero new creates. |
| 18 | Recover a managed Chat outbox entry | Stop after provider acceptance and before local settlement. Confirm the original link when the provider supports it, or retain an explicit unknown outcome. |
| 22 | Derive callback tenant from trusted ingress | A callback on east's connection names west in its payload. West's Ash record, Loom history, and provider journal show zero changes. |
| 23 | Release capacity after a confirmed cancellation | The cancellation frees the slot once. A delayed event notice cannot reserve it again. The next booking requires its own approval. |
| 25 | Roll back while a worker is finishing | Two operators compete against one definition revision. The winning activation completes the job once. The retired worker's result is refused. |
| 26 | Interrupt a native Jido Handoff | Stop once after acceptance and once after release. Read each stored outcome and check the successor execution count. |
| 29 | Interrupt and tamper with attachment import | Cut off the download, then change a saved file at the original path. Only complete, verified bytes can produce the receipt. |
| 32 | Overlap caller-owned and agent-owned AI Sessions | Reuse fixture tool IDs while requests overlap. Each Thread and caller receives only its own results and context. |
| 35 | Compare a fixed check across Realm providers | Use the same source and fixed test on supported local and Docker runners. Compare staged contents, verdict, and cleanup. |
| 37 | Reopen durable Memory after a correction | A fresh process recalls the corrected record. A control scope retains its own record. |
| 41 | Recover a supervised monitoring sensor | Restart the sensor while its definition changes. The replacement uses the current definition and records one observation per sample. |
| 42 | Respect rate limits during Connect pagination | A controlled clock and a partial search verify the wait interval, request budget, cursor, and incomplete result. |
| 43 | Isolate a failing item in a durable inbox | One item exhausts its attempts and retains its failure history. Later valid items complete. |
| 44 | Book across a daylight-saving change | Apply the declared policy for missing and ambiguous local times. Confirm the provider event against the chosen instant. |
| 45 | Reapprove an invoice after the amount changes | A changed source amount needs fresh approval. The fixture ledger receives the revised amount only after that decision. |
| 46 | Import a versioned spreadsheet | Store the expected cell types, blanks, and cached formula values with their source range and exact attachment revision. |
| 47 | Publish the approved CMS revision | A provider edit advances the source after preview. Confirm publication only after approval for the new digest. |
| 48 | Run Docs and Calendar through their default HTTP clients | Local transport journals show the conditional fields, Calendar IDs, and normalized replies for the full agent path. |
| 52 | Keep the last verified support queue view | When a middle Zendesk page fails, the UI shows the last complete counts and their age. |
| 53 | Enforce the Jido AI tool-loop budget | The scripted model repeatedly requests tools. The configured limit bounds tool runs and effects and produces the expected terminal result. |
| 54 | Refresh evidence with Core's browser tools | Change a local fixture page between requests. Verify the new fetch and the source revision used by the agent. |
| 55 | Recover an MCP tool call after disconnect | A local read-only ArborMCP fixture disconnects mid-request. The outcome reaches only the owning turn. |
| 56 | Import a Gmail attachment through the real connector | Observe raw message and attachment references through Connect. Replay leaves one Realm file with the correct digest. |
| 64 | Repeat checkpoint contention on PostgreSQL | Qualify the AshJido adapter. Race independent connections and verify one committed revision. Guard external effects separately from the revision check. |
| 65 | Recall a corrected fact through Memory KG | Qualify the TripleStore adapter. Reopen the store and verify the corrected relationship and its provenance under the current grant. |
| 66 | Run the durable recall contract through Mem0 | Resolve the full dependency set before promotion. Verify a corrected scoped recall through the adapter. |
| 68 | Diagnose a failed rollout from Studio | Qualify V3-compatible Studio. Verify the address, activation, pending turn, and refusal in the operator view. |

## Combine the checks into larger uses

- **Release recovery.** Join review items 58, 63, 24, 30, 36, and 4. The
  operator approves an exact release candidate, watches workers finish or
  recover, and sees the confirmed draft and its notification.
- **Incident from detection to repair.** Join 60, 59, 49, 13, 38, and 61.
  Observe detection, evidence collection, reassignment, approval, and the
  saved outcome across the original conversation and the operator view.
- **Two-node operations.** Join 67, 15, 5, 10, and 69. Use a host-owned
  placement rule for the test. The inspected Core revision uses local
  registries and provides the durable activation and persistence contracts.
  The host owns active-node selection. Use Core's span mapping and a
  host-configured SDK and exporter. The two proposals use Core as their
  Jido dependency.
- **Coordination under pressure.** Join 51, 12, 39, 7, and 62 when multiple
  agents and operators compete for the same resources. Keep a separate
  provider journal for each confirmed action.
