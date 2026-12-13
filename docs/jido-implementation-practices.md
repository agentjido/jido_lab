# Jido implementation practices

These practices come from Jido Lab integration checks. Each round starts at a public SDK boundary and checks the result in a store, a provider journal, or a runtime API. The checks use real SDK packages with controlled service fixtures.

## Best practices

1. **Start at the public boundary.** Send a typed Signal to a running agent
   or use the package ingress. Use the same boundary in the Workbench and
   ExUnit. Keep fixture setup and independent observations in the scenario.
2. **Use the SDK to coordinate the work.** Put reusable operations in
   Actions. Use a Flow when one result controls another step, several checks
   run in parallel, or a turn waits for a signal. Declare managed workers and
   their report routes in the agent topology. Carry the observed value and
   its revision through the handoff.
3. **Control outside inputs and run the real integration.** Script model
   tool requests and provider responses. Use real local stores and Realms
   where practical. Match the client result shape and exercise the default
   client through a local HTTP fixture when request encoding matters.
4. **Bind authority to the exact operation.** Get the actor and connection
   from trusted runtime context. Bind approval and completion to their
   original target, session, content, and revision as applicable. Recheck
   grants before an effect or delivery.
5. **Design recovery before retry.** Save intent before an ambiguous write.
   Read the provider or store before retrying. Accept an exact replay and
   reject a changed replay before another effect. Commit related durable
   changes together when they share a store.
6. **Prove the effect and the refusal.** Independently read the file,
   record, provider journal, or runtime state. Match expected errors by
   type or reason and check that the refused effect is absent. Exercise
   the first call, overlap, lost reply, or restart when the contract
   depends on it.
7. **Keep the evidence for the original turn.** Correlate by signal span,
   turn ID, and the applicable resource ID. Preserve the trace when
   observation or cleanup fails. Record a lost reply as an unknown outcome
   so a later read can resolve it. Use ExUnit to decide pass or fail.

For a new case, record the ingress, the identifier that must survive the
handoff, and the observation that decides the result. See the
[cross-journey application](#cross-journey-application) and the numbered
records below for examples.

## Improvement goal

Complete 100 numbered rounds. In each round, confirm one gap in SDK use or
data flow, fix it in the Lab, and run a focused check. Record the finding,
practice, and evidence here.

At rounds 20, 40, 60, 80, and 100, review all active scenarios against the
practices. Apply each practice where the same gap exists. Put repeatable rules
in the scenario instructions or suite when they apply across journeys. Run the
full offline suite and record the coverage, changes, and exclusions before the
next round.

Record upstream SDK bugs in the [Jido sharp edge backlog](plans/jido-sharp-edge-backlog.md).
Include the package, a minimal reproduction, expected and actual behavior, and
the Lab workaround. Use Lab changes and Markdown for this goal.

## 01. Reconcile Calendar events before retrying a write

**Finding.** The Calendar fixture returned `id`, but the Jido Connect normalizer returns `event_id`. A lost create reply also left a reserved Ash row with no event receipt. The next due signal could try the same create again.

**Practice.** Use the normalized provider fields. Derive a stable event ID from the durable request, read that ID before a create, and permit a create only after a typed 404. Verify the returned event before you write its receipt.

**Check.** The [contested slot case](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/scenario_test.exs) ran both the normal path and an accepted create with a lost reply. A replacement worker found the existing event and saved its receipt. Two reservations made two create calls in total.

## 02. Check the current grant before Memory recall

**Finding.** The Chat route recalled Memory before it read the Ash grant. A stale index could return a positive recall count after withdrawal.

**Practice.** Give the grant check and the answer separate steps in a route Flow. Use the grant step's output to order the work. Read the managed Memory collection only on the path with an active grant.

**Check.** The [withdrawal case](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs) retained the revoked entry across restart. The restarted agent returned zero recalled records. The control conversation kept access to its own current source.

## 03. Save the provider message ID from a Chat completion

**Finding.** Software Delivery stored the ID of the Jido Signal as the Telegram receipt. That ID identifies the completion envelope.

**Practice.** Read the provider object's ID from the typed completion payload at `data["result"]["id"]`. Keep the Signal ID for trace correlation.

**Check.** Both variants of the [publication recovery case](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/scenario_test.exs) saved Telegram message `900` in Ash. A replay returned the same receipt and sent no second message.

## 04. Check the saved payload when Chat replays a message

**Finding.** Document Work accepted any comment that reused a saved message ID. It returned success even if the incoming text differed from the comment in Ash.

**Practice.** Bind the replay key to the normalized payload that drives the effect. Accept the saved result for an exact replay. Report a conflict when the same key carries different content.

**Check.** The [document review case](../lib/jido_lab/journeys/document_work/cases/concurrent_review/scenario_test.exs) accepts an identical Telegram replay and rejects a changed comment with the same message ID. The approved document still contains the original comment.

## 05. Reopen a saved Loom wait after restart

**Finding.** Work Systems called `Loom.start_run/3` again for an existing run ID when the open signal arrived twice. The storage compare-and-swap rejected the second start, even though a valid wait already existed.

**Practice.** Load the run by its durable ID and return its existing wait. Create a run only on Loom's typed missing-record result. Group local run creation and wait creation in one transaction when they share a store.

**Check.** The [approval recovery case](../lib/jido_lab/journeys/work_systems/cases/resume_playbook_approval/scenario_test.exs) reopened SQLite and replayed the open signal. The wait ID and event log stayed the same. The original UI approval ran the release step once.

## 06. Keep a connector job on its original connection

**Finding.** Agent Operations checked the tenant and GitHub repository ID during credential rotation. A different connection in the same tenant could return the same repository and pass both checks.

**Practice.** Save the Connect connection ID when the job starts. Check the connection ID, tenant, and operation before you call the provider with a renewed lease. Let Connect validate the lease against that connection.

**Check.** The [lease rotation case](../lib/jido_lab/journeys/agent_operations/cases/rotate_connector_lease/scenario_test.exs) rejected a valid lease for another connection in the same tenant before it reached the transport. A new lease for the original connection kept the same waiting run and operation.

## 07. Keep accepted specialist reports stable within one revision

**Finding.** A second report for the same incident revision and component could replace the Ash row after the coordinator staged the evidence in Realm.

**Practice.** Use the component and revision as the acceptance key. Accept exact replays. Require a new revision for changed data so that the record and staged evidence refer to the same reports.

**Check.** The [incident transfer case](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario_test.exs) replayed the gateway report and then changed its archived flag. Ash kept the accepted report, the Realm digest stayed the same, and remediation ran once.

## 08. Route support requests to the agent's bound case

**Finding.** The Support Operations agent authorized every request against a hard-coded case ID. Even an authorized operator could act on a different case than the one the agent represented.

**Practice.** Put the case ID in the running agent's state. Use it for the AshJido lookup, the approved publish command, and the Realm evidence path. Keep the Chat principal check in the resource policy.

**Check.** The [authorized Chat case](../lib/jido_lab/journeys/support_operations/cases/authorized_chat/scenario_test.exs) bound the agent to case T-28 and left the same owner's T-17 record untouched. The [transfer case](../lib/jido_lab/journeys/support_operations/cases/transfer_case/scenario_test.exs) still rejected the former owner and cross-tenant requests.

## 09. Bind Chat destinations to the staged release

**Finding.** Content Publishing stored the manifest digest and message ID. Later signals supplied the Chat client and rooms again. A changed binding could send the approved content to a different room or direct deletion at the wrong room.

**Practice.** Save the client ID and room IDs with the staged approval. Use those IDs when you send or retract a message. Permit a live credential refresh that keeps the same binding.

**Check.** Both variants of the [staged release case](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/scenario_test.exs) tried substituted rooms. The Loom wait remained open and the transport recorded zero extra sends or delete calls. The original binding completed each variant.

## 10. Pass one Realm observation through the Jido Flow

**Finding.** Coding Agent issue intake read the Realm file, then called an Action callback directly. That Action read the same file again before recording the proposal.

**Practice.** Give the read and proposal separate Flow steps. Pass the bytes and revision as step data. Reuse the proposal state update in both routes. Keep the revision check on the later write.

**Check.** The [issue-to-draft case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_issue_to_draft/scenario_test.exs) recorded one Realm revision read in the intake trace. The [exact revision case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_exact_revision_approval/scenario_test.exs) still requires the saved revision for approval.

## 11. Fail a scenario cleanly on unexpected SDK evidence

**Finding.** An observation that returned an unexpected success tuple could raise in the run loop. This bypassed the scenario's resource cleanup.

**Practice.** Handle an unexpected step result as a recorded failure. Include the step label and result in the diagnostic. Use the same cleanup path as other failed steps.

**Check.** The [Lab runner check](../test/jido_lab/run_test.exs) returned a success tuple with an unexpected provider revision. The run failed at the observation, called its close callback, and cleared its state.

## 12. Compare Calendar times as instants

**Finding.** Calendar recovery compared normalized timestamps as strings. The Connect normalizer preserves the UTC offset in the provider response. An equivalent time with a different offset failed the booking check.

**Practice.** Match the calendar and event IDs exactly. Parse the start and end timestamps and compare their instants. Reject malformed times and mismatched slots.

**Check.** Both variants of the [contested slot case](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/scenario_test.exs) used the real Calendar normalizer on fixture responses with a nonzero offset. The booking and recovery paths still saved the correct receipts.

## 13. Let the Chat plugin deliver and confirm agent replies

**Finding.** The Team Communication scenario called `Chat.send_text/4` after the agent returned its answer. This bypassed the agent's declared Chat command and the plugin's completion route.

**Practice.** Build a typed Chat command from the admitted client, room, and message IDs. Return a delivery directive from the Flow. Consume the completion and correlate it by request ID. Observe both the provider transport and the agent's receipt.

**Check.** The [withdrawal case](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs) checks the provider request body and the completion receipt for the original question, its replay, and the control conversation.

**Upstream.** The inline Flow step could not call a private function of the enclosing agent. The [sharp-edge backlog](plans/jido-sharp-edge-backlog.md#lab-edge-016--inline-route-flow-steps-cannot-see-agent-local-functions) contains the reproduction.

## 14. Check a Harness worker's write scope before commit

**Finding.** Software Delivery committed the whole worktree before it checked which files the worker changed. A rejected worker result could still advance the candidate branch with extra files.

**Practice.** Start the worker from a clean checkout. Check the worktree and the expected file before the commit. Pass the approved path explicitly to Git so unrelated files cannot enter the commit.

**Check.** The [publication recovery checks](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/scenario_test.exs) ran the ACP fixture with an extra file write. The prepare signal failed, Git kept its base commit, and Ash had no candidate. Both recovery variants still passed.

## 15. Reopen the Holon ledger without reseeding the budget

**Finding.** Work Systems always inserted the initial Ash budget when it opened SQLite. Opening a saved inbox failed on the budget's primary key.

**Practice.** Seed only missing records. Compare the saved budget, revision, and inbox before and after the storage restart. Then call Holon recovery from a running agent.

**Check.** The [stockroom recovery case](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/scenario_test.exs) reopened SQLite with a budget of 60 and two saved entries. Holon reused the Realm artifact and the supplier journal still contained two purchase requests. The test ran twice.

## 16. Check the verified actor on an incident approval

**Finding.** Incident approval read the owner from the UI payload. An approval from a different caller could pass the owner and revision checks when the payload matched.

**Practice.** Compare the verified caller in Action context with the approved owner and the current Ash record. Use the UI payload to identify the evidence and version.

**Check.** The [incident transfer case](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario_test.exs) presented the current approval with a different verified actor. The Loom run remained waiting, Ash saved no approval, and Connect received zero writes. The new owner then approved the effect once.

## 17. Reconcile a reviewed document before appending again

**Finding.** Document Work could append the same comment during a change notice after Docs applied the approved write and its reply was lost.

**Practice.** Save the approved digest before calling Connect. Keep the provider revision as the write guard. When the current document has the approved bytes and a new revision, record that result. A changed draft needs its own approval.

**Check.** The [document review case](../lib/jido_lab/journeys/document_work/cases/concurrent_review/scenario_test.exs) exercised a stale conditional write and a lost reply after provider acceptance. The replayed change notice saved revision `rev-3` with one successful append.

## 18. Return the stored completion after worker reactivation

**Finding.** Agent Operations had no completion clause for a valid current activation after another activation already completed the job. The handler could fail instead of returning the stored receipt.

**Practice.** Check the live activation when you admit a completion. Once the job is complete, return the original durable receipt for an accepted replay. Keep the writer's activation ID stable.

**Check.** The [worker rollout case](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) stopped and reactivated the restored worker after completion. The new activation read the original completion. The Ash receipt kept its original activation ID.

## 19. Keep worker version in the deployed definition

**Finding.** The worker probe used a route default for the release number. Jido merges signal data over route defaults, so a probe could report against a version that the worker did not run.

**Practice.** Select the version-specific Action in the deployed definition and register it with the codec catalog. Use route defaults only for values the caller can override.

**Check.** The [worker rollout case](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) sent release 1 to the canary and release 2 to the control. The canary still returned its version 2 queue failure, and the version 1 control passed.

## 20. Compose Realm Actions as tool Flows

**Finding.** The Coding Agent wrappers called each Realm Action's `run/2` callback directly. That path skipped the packaged Action's execution boundary.

**Practice.** Declare each tool as a small Flow with an explicit input map for the Realm Action. Bind the work Realm in that map. Keep the tool schema narrow so the model cannot select a different Realm or execution mode.

**Check.** The [Coding Agent cases](../lib/jido_lab/journeys/coding_agent/cases/) ran 17 offline checks with the real AI tool dispatch and Realm Actions. The fixtures verified file discovery, reads, edits, and the downstream revision checks. Docker and live inference were excluded.

## Checkpoint 20

Reviewed 30 runnable cases in 10 journeys. The [scenario instructions](../lib/jido_lab/journeys/AGENTS.md)
now cover Flow inputs, verified context, replay identity, provider receipts,
and independent evidence. The shared runner closes resources when an observer
raises. The issue-to-draft Workbench test checks the two Flow steps and the
Realm read in the first turn trace.

Three AshJido reads depend on the process-local SQLite repository. Tested
`Jido.Exec.run/3` for those reads. The documented task boundary did not
carry the dynamic repository, so the existing callbacks stay in the owning
process. The Support and Work Systems reads also share a transaction with
their callers.

All 29 default fixture runs passed through the scenario runner. The full
ExUnit suite passed 54 tests with two tagged exclusions. The named Realm
stress case passed separately with the local Elixir Docker image. The
formatter and `git diff --check` passed. Live inference was outside this
checkpoint.

The [upstream backlog](plans/jido-sharp-edge-backlog.md) records the reproduced
inline route Flow scope problem as `LAB-EDGE-016`.

## 21. Keep a coding task bound to its GitHub issue

**Finding.** A GitHub event could reuse an existing task ID and change its repository or issue number. The running agent reused the pending patch and updated its issue reference.

**Practice.** Check the saved repository and issue number before the first Realm read in the route Flow. Permit updates for that issue and reject a different issue for the task.

**Check.** The [issue-to-draft checks](../lib/jido_lab/journeys/coding_agent/cases/req_llm_issue_to_draft/scenario_test.exs) reject a changed repository and a changed issue number without changing agent state. Both the full case and its Workbench trace passed.

## 22. Check Shell state before accepting a check result

**Finding.** The Coding Agent accepted a passing completion signal while Shell still had a running command. It wrote the pass report before the command finished.

**Practice.** Check the worker's current status through Shell before admitting a host-reported result. Use the check ID to reject results for cancelled or terminal checks.

**Check.** The [Shell cancellation case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_cancel_check/scenario_test.exs) rejected a result while the original worker was alive and found no report. The agent then cancelled the worker, ignored its late result, and recorded a pass for the next check after it finished.

The [upstream backlog](plans/jido-sharp-edge-backlog.md#lab-edge-017--failed-shell-cancellation-removes-the-worker-monitor)
records the related Shell fix. The regression refuses cancellation, crashes
the worker, observes the idle session, and runs another command in that session.

## 23. Bind an approved release to its publisher source

**Finding.** Content Publishing allowed a different repository to provide the same manifest bytes. The replacement source could cause a second announcement for the original release.

**Practice.** Save the approved release's source repository and tag with the manifest digest. Check the source reference before invoking the connector for approval or final publication.

**Check.** Both [release variants](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/scenario_test.exs) reject a different repository with an identical release feed. The Connect journal shows no read for the replacement source. The Loom run remains waiting and the first announcement stays in place.

## 24. Verify both worker definitions before replacement

**Finding.** The worker rollout saved the candidate digest. It accepted changed bytes at the rollback path and could report version 2 as restored. It also read the candidate again after the digest check.

**Practice.** Save both definition digests. Read each artifact once during replacement and decode those same checked bytes. Verify both definitions before you stop the running worker.

**Check.** The [worker rollout case](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) changes the rollback artifact on disk and confirms the version 2 process stays active. After the original bytes return, the same address activates version 1 and completes the job.

## 25. Return the original release and wait after a stage replay

**Finding.** A second stage signal read the provider and created a new Loom run before Ash rejected its duplicate release ID.

**Practice.** Check the release record first. Return its saved evidence for the same source and destinations. Use one local database transaction to create the first Loom wait and Ash release record.

**Check.** Both [release variants](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/scenario_test.exs) replay the stage signal. The source journal stays at one read, no announcement occurs, and the original wait and event log remain intact.

## 26. Require a confirmed Calendar event before recording a booking

**Finding.** Calendar recovery matched the event ID and times. A cancelled event with those same fields could mark an Ash reservation as booked.

**Practice.** Check the normalized event status along with its calendar, identity, and times before you save the receipt. Keep the reservation open for recovery when the provider returns a conflict.

**Check.** The [booking checks](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/scenario_test.exs) admit a matching confirmed event after a lost reply and reject a matching cancelled one. The cancelled event creates no booking receipt and causes no second create call.

## 27. Show candidate preparation and approval setup as Flow steps

**Finding.** One inline Action hid the job load, Harness preparation, and durable approval setup. Its Workbench trace could not show which operation failed.

**Practice.** Use a route Flow with an explicit dependency between these steps. Pass the checked candidate to the step that saves its receipt and opens its approval wait. Give that final step one local transaction.

**Check.** The [draft recovery checks](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/scenario_test.exs) show all three Flow steps under the same signal turn. The out-of-scope worker check still leaves Git and the Ash candidate unchanged. The Workbench tests passed.

## 28. Keep the Harness run ID with the checked commit

**Finding.** Software Delivery returned the Harness run ID in its preparation reply. Its durable candidate record saved only the commit, check, and review IDs.

**Practice.** Save the worker run ID with its candidate evidence before a restart can discard the reply. Keep the Harness run ID and the Loom approval run ID in separate fields.

**Check.** Both [draft recovery variants](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/scenario_test.exs) read the original Harness run ID after closing and reopening SQLite. The approved commit and Loom run also remain the same.

## 29. Resume a resolved connector wait with its saved callback

**Finding.** When Loom saved a callback and paused before its next step, the agent could only resume an open wait. A replay of the accepted callback could leave the job waiting for a receipt.

**Practice.** Read the saved Loom state first. For a resolved wait, compare the new callback with the payload in the projection. Run the pending step only when the payload matches.

**Check.** The [lease rotation case](../lib/jido_lab/journeys/agent_operations/cases/rotate_connector_lease/scenario_test.exs) pauses after saving the callback. It rejects a different receipt and accepts the original one. One wait resolution remains in the event log, and the other tenant stays waiting.

## 30. Bind a reviewed revision to its document

**Finding.** The review stored the base revision and draft digest. A second document with identical revision and bytes could replace the review target.

**Practice.** Save the provider document ID during first staging. Check it before later stage or approval calls. Also check the document ID in the connector reply before using its revision or text.

**Check.** The [document review checks](../lib/jido_lab/journeys/document_work/cases/concurrent_review/scenario_test.exs) reject stage and approval calls for the second document. The saved review still refers to the original document and no write occurs.

## 31. Use the Chat message schema and distinguish media from text

**Finding.** The Document Work route accepted an untyped map and treated the caption on a media group as a review comment.

**Practice.** Use the package's typed message schema in the route. Handle supported attachments before text and reject unsupported media explicitly.

**Check.** A [document ingress check](../lib/jido_lab/journeys/document_work/cases/concurrent_review/scenario_test.exs) admits a valid multi-media Signal through the Chat plugin. The agent rejects the media group and leaves the review table empty. Text reviews and single attachments still pass.

## 32. Keep the agent trace when an observer raises

**Finding.** A traced step could finish its agent turn and then lose the trace when its observer raised. The run showed the observer error without the committed SDK reply.

**Practice.** Capture the turn before you run the observation. Record the trace even when the independent check fails, and close the scenario resources.

**Check.** The [runner checks](../test/jido_lab/run_test.exs) run a real agent signal whose reply commits. A failing observer marks the run failed, keeps the trace with the reply, and stops the agent. The Workbench trace tests also pass.

## 33. Resolve the Holon cell before approving its budget

**Finding.** The stockroom Agent raised the budget and queued a purchase before it checked that the target cell existed in its runtime bindings. A missing cell returned an error after the ledger changed.

**Practice.** Use a Flow to resolve the cell in the current stockroom, commit the approval, and wake the worker in that order. Pass the resolved cell to the wake step.

**Check.** The [stockroom recovery case](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/scenario_test.exs) removes the cell from the runtime options and replays the approval. The budget and entry stay unchanged. The same approval with the correct cell completes once.

## 34. Commit the budget to the approved entry before waking its worker

**Finding.** The budget approval raised the limit and queued a reservation. It left the extra allocation available to other workers until the approved worker ran again.

**Practice.** Update the budget and authorize the named entry in the same database transaction. Wake the worker after the transaction commits.

**Check.** The [stockroom case](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/scenario_test.exs) holds the approved worker before its supplier call. The stored entry is already authorized and queued. After release, the worker creates one purchase and the ledger balances.

## 35. Check the worker's scope before saving a recoverable artifact

**Finding.** The saved-job path accepted a README artifact while an extra worker edit remained in the checkout. The ordinary candidate path already checked this boundary.

**Practice.** Check the initial worktree and verify its permitted write paths before you save either an artifact or a commit. Restore the proposal path when staging fails.

**Check.** The [saved-job checks](../lib/jido_lab/journeys/software_delivery/cases/recover_saved_job/scenario_test.exs) use a real Harness run that writes README and a second file. The agent rejects the proposal, restores README, and leaves Git, the artifact path, and the Ash job unchanged.

## 36. Follow the connector's page metadata before declaring evidence absent

**Finding.** Team Communication looked only at the first GitHub issue page. It could report that an authorized issue was missing while the issue was on a later page.

**Practice.** Request explicit pages until the issue appears or the connector reports completion. Check that the reply identifies the requested page. Use a cold VM and capture the first provider query when testing client capability discovery.

**Check.** The [withdrawal case](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs) indexes the authorized issue on page 2 and verifies the Realm copy and the scoped Memory entry. The [Connect regression](../test/jido_lab/connect_regression_test.exs) checks the first provider query and its reply metadata with the default unloaded client. [LAB-EDGE-018](plans/jido-sharp-edge-backlog.md#lab-edge-018--github-issue-list-drops-the-first-page-selector) records the fix.

## 37. Reuse the saved evidence and wait on a stage replay

**Finding.** A repeat stage signal overwrote the incident artifact and failed because the external wait was already resolved.

**Practice.** Use the saved Loom projection to identify an exact replay. Check the artifact against the staged bytes before returning the original receipt. Resolve the evidence wait and open the approval wait in one local transaction.

**Check.** The [incident transfer case](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario_test.exs) first failed with `:incident_wait_missing`. It now returns the same digest on replay. An independent read confirms the approval wait, event log, and Realm artifact stay the same.

## 38. Restore service after a rejected definition replacement

**Finding.** Jido requires the worker to be inactive during replacement. A definition conflict in the rollout path returned after the worker stopped. The durable address no longer resolved.

**Practice.** Use the same stop and replace sequence for rollout and for its conflict check. If Jido rejects the expected definition, activate the current saved definition before you return the conflict. Keep the rollout phase unchanged.

**Check.** The [rollout case](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) first failed to resolve the address after a stale definition conflict. It now probes the same address and finds version 2 with its original revision and rollout phase.

## 39. Bind a check result to the original Shell session

**Finding.** The agent saved only the status of the check. A completion with the correct check ID and a different idle session could pass while the original task was still running.

**Practice.** Save the session ID and report path when Shell admits the command. Compare both bindings on cancel and completion. Use the saved session to check worker state and the saved path to record the result.

**Check.** The [cancellation case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_cancel_check/scenario_test.exs) first accepted a passing result from a second idle Shell session. It now rejects that signal with the original worker still running and the report absent. Cancellation and the next valid result also pass.

## 40. Check the active Git branch around a Harness run

**Finding.** The agent resolved the candidate ref and checked changed paths. A worker could switch to a different branch at the same commit and still stage a valid-looking artifact.

**Practice.** Check the active branch and base commit before and after running the Harness worker. Check the active branch again before materializing a saved proposal.

**Check.** The [saved-job test](../lib/jido_lab/journeys/software_delivery/cases/recover_saved_job/scenario_test.exs) first accepted an artifact after a real Harness worker switched to `main`. It now rejects the artifact, restores the original file, and verifies that both refs and the Ash record stayed unchanged. All six Software Delivery checks passed.

## Checkpoint 40

Reviewed all 30 runnable cases in 10 journeys. Checked their agent source,
test tags, and default input against the catalog. Applied the native Chat
message schema to Planning and Monitoring, Software Delivery, Support
Operations, and Team Communication. Document Work already uses that schema.
Kept the request text and room checks in the routes that need them.

Updated the [scenario instructions](../lib/jido_lab/journeys/AGENTS.md) with
transaction boundaries, saved wait and run IDs, completion provenance,
connector pagination, active checkout checks, and trace retention. The
runner, fixture, and Workbench checks exercise those rules at their public
entry points.

All 29 default fixture runs passed through the scenario runner. The full
ExUnit suite passed 61 tests with two tagged exclusions. The named Realm
stress case also passed after OrbStack restarted. The formatter,
`git diff --check`, and practice links passed. Live inference remains optional.

The [upstream backlog](plans/jido-sharp-edge-backlog.md) records the Shell
monitor failure as `LAB-EDGE-017` and the GitHub pagination failure as
`LAB-EDGE-018`.

## 41. Accept replay of a committed booking approval

**Finding.** The route treated an exact repeat of the alternate-slot approval as a stale request after it saved the approved state.

**Practice.** Check the conversation, slot, and revision before you classify a repeat. Return the saved request once that revision has approval. Resolve the Loom wait and save the approved Ash record in one transaction.

**Check.** The [contested slot tests](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/scenario_test.exs) first failed on an exact replay with `:booking_approval_changed`. Both booking variants now accept it and preserve the Loom event log and provider events. They still reject the approval for the original slot.

## 42. Save the calendar target with its reservation

**Finding.** A lost Calendar reply left a reserved request with no saved destination. A retry given a new calendar created another event with the same local ID.

**Practice.** Save the provider calendar and Connect connection IDs in the transaction that claims the slot. Compare the saved target before recovery uses the connector.

**Check.** The [calendar recovery check](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/scenario_test.exs) first created a second event in an alternate calendar. Now it rejects the alternate target, recovers the original receipt, and observes one provider event and one create.

## 43. Validate the normalized review fields before classifying feedback

**Finding.** The GitHub normalizer preserves an invalid numeric comment commit ID. The Lab's open map schema accepted it and classified the comment as stale feedback.

**Practice.** Validate the commit ID, path, and body that the Action consumes. Let the Action reject invalid input before the stale-commit check. Keep the connector's additional comment metadata available.

**Check.** The [review comment case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_review_commit/scenario_test.exs) passes a numeric commit ID through the real GitHub normalizer. Jido reports a validation error at `comment.commit_id` and the Realm file stays unchanged. Feedback on the old and current commits still takes its expected path.

## 44. Check the same Git ref that the agent requests for publication

**Finding.** A publication call could verify a substitute Git ref at the approved commit and then send a draft request for the original ref after that ref moved.

**Practice.** Bind the tracked commit to its head ref. Use the same ref during check, review, and publication. Refuse a substitute before any connector write.

**Check.** The [draft case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_publish_draft/scenario_test.exs) moves the original ref after review. With the old behavior, the substitute passed and GitHub received a draft request. The repaired route returns `:candidate_head_changed` and the provider journal stays empty. Five Coding Agent tests passed.

## 45. Recheck the evidence grant after provider lookup

**Finding.** The agent checked the grant before a connector read. If the grant changed during the read, the agent still saved the result to Realm and Memory.

**Practice.** Check the current grant again after the connector returns and before you save its result to local stores.

**Check.** The [withdrawal test](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs) revokes a grant while handling the provider read. It first received a successful index result. The same signal now returns `:evidence_grant_revoked`, with no file and no Memory entry.

## 46. Resume a committed budget approval after a failed worker wake

**Finding.** The budget transaction advanced the revision before Holon started the worker. If worker startup failed, a retry of the same approval could no longer match the current budget revision.

**Practice.** Save the approved revision on the inbox entry. Use it to recognize an exact retry of a queued authorization. Skip the wake when the associated purchase is already complete.

**Check.** The [stockroom case](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/scenario_test.exs) makes the worker's Realm unavailable during approval. The approved entry stays queued. The original signal now wakes the worker after that failure and produces one purchase with no extra budget revision. Both Work Systems checks passed.

## 47. Record the first announcement intent before Chat can lose its reply

**Finding.** The first release announcement advanced Loom before sending. If Chat lost the reply, Ash held no approval or pending send, and replay reported a missing wait.

**Practice.** Save the approved digest and the next wait together before you send the first announcement. Treat a saved approval without a message receipt as unresolved. Require that receipt before dispatch or retraction can continue.

**Check.** The [release tests](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/scenario_test.exs) accept one provider send and lose the reply. The approval retry and finalization both report the unresolved receipt. Ash retains the approval and Chat sees one send and no delete. Both default release modes also pass.

## 48. Use one transport boundary for traced and untraced turns

**Finding.** Losing an AgentServer process produced a failed step with tracing enabled. With tracing off, the same OTP exit escaped the runner and skipped scenario cleanup.

**Practice.** Convert documented AgentServer call exits into error tuples at the shared Lab runtime boundary. Use that boundary for the normal call and trace capture.

**Check.** The [runner tests](../test/jido_lab/run_test.exs) stop the activation before a signal. Both modes now record the same error, mark the run failed, and close it. The traced run keeps the rejected turn. Four runner and ten Workbench tests passed.

## 49. Keep the turn ID when the caller loses its result

**Finding.** The trace described a caller timeout as a rejected turn. A real Jido Action could still commit after the caller timed out.

**Practice.** Record the timeout as an unknown outcome with the submitted turn ID. Keep that distinct from a known admission error.

**Check.** The [trace test](../test/jido_lab/run_test.exs) holds a running Action past the caller timeout and then lets it finish. The agent commits the state change. The trace shows the original turn ID and an unknown outcome with no observed reply. All 15 runner and Workbench tests passed.

## 50. Check the stockroom and item before dispatch to a Holon cell

**Finding.** The reserve route trusted the key in the cell map. If the key pointed to a different cell, a signal for bearings queued a purchase for belts.

**Practice.** Derive the expected cell ID from the running agent's stockroom and the requested item. Check that the resolved profile matches both values before sending the Holon signal.

**Check.** The [stockroom test](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/scenario_test.exs) substitutes the belts cell for bearings. It previously queued the other item. It now returns `:stockroom_cell_changed` and the ledger remains empty. Three Work Systems tests passed.

## 51. Check for an existing connector job before opening its wait

**Finding.** Two start signals for one tenant caused two connector reads and created a second Loom run before Ash rejected the duplicate key.

**Practice.** Look up the tenant's saved job before either effect. Return the original operation only for the same connection. Save the new wait and job in one transaction.

**Check.** The [lease rotation case](../lib/jido_lab/journeys/agent_operations/cases/rotate_connector_lease/scenario_test.exs) first failed on the duplicate Ash key. It now returns the original operation and run, with only the two expected provider reads for two tenants.

## 52. Return a linked issue only for its original repository and connection

**Finding.** The support record saved the issue number alone. A replay for another repository returned the number as though it identified an issue in that repository.

**Practice.** Save the provider repository and Connect connection with the issue number. Verify both before returning the existing issue receipt.

**Check.** The [support replay case](../lib/jido_lab/journeys/support_operations/cases/authorized_chat/scenario_test.exs) substitutes another repository after restart. The previous route accepted it. Now it rejects the substitution, keeps the original link, and records one provider issue. Both Support Operations cases passed.

## 53. Check the Realm workspace identity before completing an import

**Finding.** The completion route could approve attachment bytes from a different Realm if the path and content digest matched.

**Practice.** Give the intended Realm a stable workspace ID when you open or reopen it. Use `Host.info/1` to check that ID before staging or completing the import, then check the bytes.

**Check.** The [attachment test](../lib/jido_lab/journeys/document_work/cases/recover_attachment/scenario_test.exs) copies the exact bytes into an unrelated memory Realm. The previous route completed the record. It now refuses the second workspace, while the normal restart and replay still complete once. All six Document Work tests passed.

## 54. Carry the collected incident evidence through a route Flow

**Finding.** The stage trace showed one Action for report collection, the Realm write, and the Loom wait. It could not identify which boundary failed.

**Practice.** Use a Flow step to collect the reports and compute the digest once. Pass the artifact and revision to the next step, which stages it and opens the approval wait.

**Check.** The [incident case](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario_test.exs) now sees both named Actions under the stage signal. The artifact digest and original wait still survive replay.

## 55. Correlate trace events with the submitted signal span

**Finding.** Two live captures with the same caller turn ID used the same telemetry handler name. The second capture could detach the first. Raw SDK calls also exposed a worker ID collision inside one Jido instance.

**Practice.** Make a native child span for each signal. Use it to identify the telemetry handler. Match its trace and parent span IDs as well as the turn ID before collecting events.

**Check.** The [overlapping captures](../test/jido_lab/run_test.exs) now start two agents on the same Jido instance. Both turns commit with the shared caller ID and each trace records its own Action. [LAB-EDGE-019](plans/jido-sharp-edge-backlog.md#lab-edge-019--one-jido-instance-accepts-colliding-caller-turn-ids) records the fix.

## 56. Use the Chat item ID to identify a booking request

**Finding.** Calendar admission keyed requests by Telegram's message ID. Equal message IDs in two rooms collided before the second Loom wait could open.

**Practice.** Use the normalized Chat item ID as the request key. Save the room and provider message ID for the reply. Derive the Calendar event ID from the complete request key in the provider's accepted alphabet.

**Check.** The [contested slot fixture](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/scenario_test.exs) sends two updates from different rooms with the same message ID. The old route refused the second room. Both requests now open independent waits, book separate slots, and send replies to the original rooms. All four Planning and Monitoring tests passed.

## 57. Restore the approved Git path after a rejected Harness edit

**Finding.** An out-of-scope Harness change stopped the candidate commit but left the edited README in the worktree. A retry still found a dirty checkout after the extra file was cleared.

**Practice.** When a worker fails before the commit, check the same branch and base again. Restore the approved path in the Git index and worktree. Preserve unrelated paths for inspection.

**Check.** The [Harness rejection test](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/scenario_test.exs) found edited bytes after the original failure. The route now keeps the base ref, restores the README, preserves the unrelated edit, and leaves the candidate record empty. All six Software Delivery tests passed.

## 58. Reject future reports before they can change incident history

**Finding.** The incident route treated all revisions different from the current revision as obsolete. A report for an unissued revision could replace the archived report.

**Practice.** Compare the report revision with the saved revision. Save equal revisions as current and archive reports with lower revisions. Reject reports for future revisions before any write.

**Check.** The [handover case](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario_test.exs) sends revision 3 while revision 2 is active. The original route archived it. The new route rejects it and preserves the revision 1 archive and current gateway report.

## 59. Save a confirmed retraction and cancel its wait together

**Finding.** A release could save a Loom cancellation and then fail to save the Ash deletion receipt. The business record and its playbook disagreed.

**Practice.** Confirm the Chat message is absent before the transaction. Save the Loom cancellation and Ash receipt together in the same repository transaction.

**Check.** The [release test](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/scenario_test.exs) forces the receipt write to fail after Telegram has removed the message. The original route saved a cancelled run. The new route keeps the wait open and saves the cancellation and receipt together on retry. All four Content Publishing tests passed.

## 60. Open the booking wait and save its request in one transaction

**Finding.** Calendar admission saved a Loom run and wait before it inserted the booking request. A failed insert left an unreachable wait.

**Practice.** Use the shared repository transaction for run creation, wait opening, and the domain record that points to the run. Return the saved request only after all three writes succeed.

**Check.** The [booking test](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/scenario_test.exs) rejects the Ash insert using SQLite. The old route left a Loom row. The new route leaves no row, then opens one reachable wait when the same signal succeeds on retry. All five Planning and Monitoring tests passed.

## Checkpoint 60

Reviewed all 30 runnable cases in 10 journeys. Checked their agent source,
guide, and verification tag. Ran every default fixture through the catalog.
This exercised the shared trace change in all 15 cases that enable traces.

Applied the shared transaction rule to incident intake, worker rollout
staging and approval, and Software Delivery candidate approval. Verified that
the existing reactivation and replay scenarios still pass. Updated the
[scenario instructions](../lib/jido_lab/journeys/AGENTS.md) with Chat item
identity, saved connector and Realm targets, receipt transactions, checkout
recovery, and span correlation.

All 29 default fixture runs passed. ExUnit passed 72 tests with two tagged
exclusions. The named Realm stress case passed in cached local Docker.
The formatter, `git diff --check`, and the 60 practice records and links
passed. Live inference remains optional.

[LAB-EDGE-019](plans/jido-sharp-edge-backlog.md#lab-edge-019--one-jido-instance-accepts-colliding-caller-turn-ids)
records the SDK worker collision exposed by overlapping trace captures.

## 61. Complete the release playbook after the second Chat receipt

**Finding.** The release route marked Loom successful before the second Chat send. If the provider accepted the message and lost the reply, the journal claimed a completed release without a receipt.

**Practice.** Check the open wait and save the send intent. After Chat confirms the delivery, save its receipt with the Loom transition in one transaction. Keep an unknown delivery pending until it can be confirmed.

**Check.** The [release test](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/scenario_test.exs) loses the second Telegram reply. The original route marked the playbook successful. The new route keeps the original wait, reports the unknown delivery on retry, and makes no extra send. All five Content Publishing tests passed.

## 62. Verify the full parent list when recovering an accepted change

**Finding.** The saved-job route checked only the first parent when it recovered a candidate already present in Git. A merge with the same README bytes could pass as the reviewed change.

**Practice.** Read the full parent list from the candidate. Require exactly the saved base as its parent, then check the saved bytes and changed paths.

**Check.** The [saved-job test](../lib/jido_lab/journeys/software_delivery/cases/recover_saved_job/scenario_test.exs) puts a two-parent commit with matching README bytes on the candidate branch. The original route accepted it. The updated route refuses it and leaves the approval empty. All seven Software Delivery tests passed.

## 63. Bind the first coding issue to the work Realm's configured repository

**Finding.** The issue Flow checked a task's saved repository on replay, but the first signal could name a different repository and still prepare a patch for this Realm.

**Practice.** Put the repository identity in the running agent's setup. Check it before reading the Realm or proposing a patch. Keep the saved task and issue binding for later signals.

**Check.** The [issue-to-draft test](../lib/jido_lab/journeys/coding_agent/cases/req_llm_issue_to_draft/scenario_test.exs) sends the same issue contents with a different repository on the first signal. The old Flow created a pending patch. The updated Flow refuses the signal, keeps its starting state, and accepts the configured repository. All six affected Coding Agent tests passed.

## 64. Require a provider review ID before approving a candidate

**Finding.** The delivery route accepted an untyped review map. A review with ID zero could become the recorded approval for publication.

**Practice.** Use the Action schema to check the nested review ID, repository, commit, and state before reading the candidate file. Keep the repository and commit match in the route.

**Check.** The [draft publication test](../lib/jido_lab/journeys/coding_agent/cases/req_llm_publish_draft/scenario_test.exs) changes a normalized review ID to zero. The original route accepted it. The updated route refuses it and publication stays blocked with zero connector requests. All six draft and issue-to-draft tests passed.

## 65. Resolve every queued work cell before activating recovery

**Finding.** Holon recovery could start an available worker and then report a missing cell. The caller saw a failed recovery while a recovered worker could dispatch a purchase.

**Practice.** Read the queued cell IDs. Validate each ID against the configured stockroom and item. Start the resolved workers through the Holon runtime only after the full binding check passes.

**Check.** The [stockroom test](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/scenario_test.exs) omits one configured cell after interrupting the other worker. The original route started the interrupted worker. The new route reports the missing cell with no new activation or supplier request. All four Work Systems tests passed.

## 66. Check the grant again before creating a Chat delivery

**Finding.** The conversation could recall evidence with an active grant. A withdrawal after recall still allowed the contents into the signal reply and the Chat command.

**Practice.** Recheck the grant after recall and before creating the delivery directive. Use the same authorized result for the turn reply and the Chat message.

**Check.** The [conversation test](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs) withdraws the grant when the native answer Action finishes. The original turn exposed the recalled evidence. The new turn returns an empty recall and delivers the same safe reply. All three Team Communication tests passed.

### Round review after 66

Some findings apply an established practice to a different route. For
example, rounds 14 and 35 both check Harness write scope. Rounds 25 and 51
both prevent duplicate Loom waits on replay. The tests exposed separate
code paths, while each pair supports one general rule.

For the remaining rounds, record a new failure mode or an untested SDK
integration with observable evidence. Apply repeated rules to other cases
during the checkpoints. Add those changes and their checks to the
checkpoint record.

## 67. Observe Holon completion on the native Signal Bus

**Finding.** The stockroom case polled Ash to detect worker completion. It could pass even if Holon failed to publish a completion signal after saving the result.

**Practice.** Subscribe to the worker's Signal Bus before releasing its fixture gate. Match the event type, cell, entry ID, and status. Read the resulting ledger entry independently.

**Check.** The [stockroom fixture](../lib/jido_lab/journeys/work_systems/cases/recover_work_cell/scenario_test.exs) receives separate completion IDs before and after budget approval. Both signals name the original inbox entry. The saved phases and supplier receipts still match. All three work-cell tests passed.

## 68. Recover a durable turn result by address after passivation

**Finding.** Rollout only used synchronous probe replies. It did not check that the result survives abandonment of the caller handle and passivation of the worker.

**Practice.** Use the stable address and a known turn ID with result handoff. Read that exact result before you acknowledge it. Keep the worker passivated during the read.

**Check.** The [rollout fixture](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) reads the same durable result after stop, rejects an acknowledgement for another turn, and clears the exact result. A new probe then succeeds on the restored definition.

## 69. Store Chat completion evidence through the Memory plugin

**Finding.** The conversation copied its last delivery into a general agent state map. That map kept the provider receipt but had no causal link to the completion Signal.

**Practice.** Use a bounded state-backed Memory collection and a `Memory.remember/3` directive from the typed completion handler. Recall through the public API and keep the source signal ID with the receipt.

**Check.** The [conversation fixture](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs) reads the receipt for each original, replayed, and control question. The three completion IDs differ even when the provider fixture uses the same message ID. All three Team Communication tests passed.

## 70. Verify stale approval at the native UI routing boundary

**Finding.** The Calendar case sent a stale approval Signal to the agent. It exercised the business rule while skipping Jidoka UI's protection against clicks from an earlier panel revision.

**Practice.** Build the current surface from the saved request. Route the original interaction against that surface. Check the native stale-region error before sending a Signal. Keep the agent check for callers that already have an old Signal.

**Check.** The [contested-slot case](../lib/jido_lab/journeys/planning_monitoring/cases/contested_slot/scenario_test.exs) verifies both boundaries. Jidoka UI refuses the old click, the agent refuses the old Signal, and the current approval still books one alternate slot. All six Calendar and playbook approval tests passed.

## 71. Collect specialist replies in a native Flow map

**Finding.** The incident case started two supervised Tasks in its scenario code to collect agent replies. The coordinator had no signal route for this part of the integration.

**Practice.** Put the specialist collection behind one typed coordinator signal. Use a Flow map for the same Action over multiple specialists. Let each Action send a signal to its bound running agent. Keep the delayed delivery in the scenario fixture.

**Check.** The [incident handover test](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario_test.exs) observes both request Actions in the coordinator turn and their reports in declaration order. The replacement specialist and delayed report still pass through the later revision checks.

## 72. Match completed tool results to call IDs in the committed Thread

**Finding.** A count of two calls in the ReAct reply did not prove that the runtime kept both exchanges in the conversation it supplies to later requests.

**Practice.** Read the agent's Session through the Thread projection API. Match the request ID, tool name, arguments, and result call ID. Keep the fixture check of the external Realm state.

**Check.** The [lookup case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_trace_lookup/scenario_test.exs) sees two distinct IDs and the expected grep and read parameters in the committed Thread. Each tool result matches its own ID and both files remain unchanged.

[LAB-EDGE-020](plans/jido-sharp-edge-backlog.md#lab-edge-020--an-inline-flow-map-can-compile-before-its-action-target)
records the separate compiler dependency bug exposed by round 71.

## 73. Replay the Harness completion after the worker exits

**Finding.** Software Delivery used the summary from `Run.await/2`. It had no evidence that Harness retained the terminal event for the exact run.

**Practice.** Read the output cursor from `Run.info/1`. Replay one event from immediately before that cursor. Check the run ID, sequence, and terminal type before pruning the journal.

**Check.** The [Software Delivery fixture](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/scenario_test.exs) shows the completion cursor and checks that the journal is pruned. The original run ID remains in the candidate record after restart. All seven Software Delivery tests passed.

## 74. Keep a failed inference request out of the next context

**Finding.** The coding lookup only checked a completed ReAct exchange. It did not exercise context selection after the inference client returns an error.

**Practice.** Inject the failure through the inference client. Match the committed Thread outcome to the failed request. Use the projection API to check that it excludes the failed request and still includes the previous completed exchange.

**Check.** The [lookup case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_trace_lookup/scenario_test.exs) finds the failed request under its own ID, observes the exclusion decision, and confirms that both Realm files stay unchanged. The case passed.

## 75. Bind a Memory read grant to the reply Flow

**Finding.** The conversation read complete records from its external Memory collection. Adding provider metadata to a record would also place that metadata in the reply inputs.

**Practice.** Use a named root Flow with a Memory read grant. Declare the fields and result limit on the grant. Set the native recall Action's `enabled` parameter from the current business grant. Check the business grant again immediately before Chat delivery.

**Check.** The [conversation fixture](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs) reads the provider issue number from the store, while the live reply receives only title and URL. The test that withdraws the grant after recall still passes. All three Team Communication tests passed.

## 76. Store the prepared Connect action with the draft it authorizes

**Finding.** The Docs case prepared the write inside its approval handler. An approval could identify the draft while the handler created a new execution snapshot after the review.

**Practice.** Prepare during staging. Store the portable Connect snapshot and put its ID in the UI action. Load that snapshot for commit with the original input. A new provider revision gets a new plan and approval.

**Check.** The [Docs review fixture](../lib/jido_lab/journeys/document_work/cases/concurrent_review/scenario_test.exs) rejects a different plan ID for the same draft without starting a provider write. A rebased draft has its own plan. The lost-reply branch still recovers the one accepted write. All seven Document Work tests passed.

## 77. Export the caller-owned Session without changing the agent's Session

**Finding.** The patch review verified one agent-owned conversation. It did not prove that an explicit caller Session can use the same running agent with its own Thread.

**Practice.** Pass the serialized caller Session through the SDK request context. Decode and append the returned Thread entries on the caller side. Compare the running agent's Session before and after the request.

**Check.** The [patch review case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_review_patch/scenario_test.exs) sees one complete tool exchange under the caller's request ID. The original agent Session is identical and the Realm is unchanged. The case passed.

## 78. Join independent Git checks in a native Flow parallel component

**Finding.** Software Delivery wrapped the worker, committed-byte check, and changed-path review in one Action. The trace could only show the combined result.

**Practice.** Commit once, then run independent read-only checks against the same commit in named parallel Actions. Save the candidate and open the approval wait only after both results are present.

**Check.** The [Software Delivery fixture](../lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply/scenario_test.exs) observes both checks between the commit and the durable candidate record. The saved candidate and published draft still use the same commit. All seven Software Delivery tests passed.

## 79. Route the release decision through a native Flow choice

**Finding.** One Action decided whether to send a new announcement, retract one, or return the saved receipt. The trace hid the boundary between the source check and the selected effect.

**Practice.** Return a decision from the Action that checks the approved source. Use a Flow choice to pass the inputs for the selected effect. Give completed releases a branch that reads the saved result without another provider write.

**Check.** The [release fixture](../lib/jido_lab/journeys/content_publishing/cases/retract_staged_release/scenario_test.exs) traces the source check before finalization. The retained source sends one second announcement, the withdrawn source deletes one original announcement, and the final replay adds no effect. All five Content Publishing tests passed.

## 80. Keep the input of a tool call that raises

**Finding.** The trace attached tool arguments to the stop event. An exception from the provider recorded the failed call without its arguments.

**Practice.** Put the selected input metadata on the span before calling the tool. Attach tool output only when the call returns. Keep the exception outcome and its input in the same turn.

**Check.** The [runner test](../test/jido_lab/run_test.exs) sends a real signal to a running agent with a provider that raises. Before the fix the call row had a nil input. Now it keeps the fixture document ID with the exception status. All seven runner tests passed.

## Checkpoint 80

Reviewed all 30 runnable cases in 10 journeys for distinct SDK coverage,
public signal inputs, separate observations, and an executable fixture.
Updated the [scenario instructions](../lib/jido_lab/journeys/AGENTS.md)
and [coverage map](integration-journey-map.md) with the new Flow, Harness,
Connect, Memory, and Thread practices. Applied the trace exception change to
all opted-in cases through the shared helper.

Reapplied checkout-scoped cleanup to the saved Harness job. The previous
cleanup could restore README.md after the worker switched to the wrong
branch. The fixture now checks the rejected save, the absence of any
artifact or job row, and the other checkout's preserved working bytes.
An out-of-scope edit on the expected branch still restores only README.md.

All 29 default catalog fixtures passed. ExUnit passed 80 tests with two
tagged exclusions. The named Realm stress test passed in cached local
Docker. Formatting, diff checks, the 80 practice records and links, and
the 30 scenario guides and test tags passed. Live inference was excluded.

## 81. Clear a new write intent when Connect refuses an expired plan

**Finding.** Docs saved a write intent before commit. When Connect returned its typed expiration error, the record still indicated a possible provider write.

**Practice.** Keep the intent for unknown provider outcomes. Clear a newly saved intent on a known pre-execution refusal. Preserve any earlier unresolved intent during that cleanup.

**Check.** The [Docs review fixture](../lib/jido_lab/journeys/document_work/cases/concurrent_review/scenario_test.exs) advances the Connect clock to the saved plan's expiry. It observes the native error, zero provider writes, and no saved write intent. The lost-reply fixture still reconciles its accepted write. All eight Document Work tests passed.

## 82. Require an executed test for a passing Workbench verdict

**Finding.** Mix returns exit code zero when it selects a tagged test that ExUnit skips. Workbench displayed that run as passed.

**Practice.** Use the structured ExUnit results as evidence of execution. Require a passing check for a green verdict. Preserve skipped counts and the process output.

**Check.** The [verification test](../test/jido_lab/verification_test.exs) runs a real Mix subprocess with one tagged skipped test. It now reports an unavailable verdict with the skipped check still visible. The runner and Workbench tests passed.

## 83. Verify quiesce and resume on the same canary activation

**Finding.** The rollout checked passivation and activation replacement. It did not check temporary admission control while the same process stays active.

**Practice.** Quiesce the selected worker before maintenance that needs closed admission. Observe the public admission state and try a real signal. Resume the same worker and check its version again.

**Check.** The [rollout fixture](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) observes a rejected canary probe with the revision unchanged. The control worker still answers. The same canary activation accepts a new probe after resume. The case passed.

## 84. Cancel an exact durable Flow wait by turn ID

**Finding.** The rollout only completed worker probes. It did not exercise cancelling a waiting Flow through the worker's stable address.

**Practice.** Submit the wait with result handoff. Record the accepted turn ID. Reject cancellation for another ID. Cancel the matching turn and read its terminal result before acknowledgement.

**Check.** The [rollout fixture](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) observes one native wait. A different ID leaves the same turn waiting. Cancellation retains the exact cancelled result, removes the wait, and the worker accepts a new probe. The case passed.

## 85. Check the decoded definition version against its rollout slot

**Finding.** The rollout accepted any valid worker definition in either artifact slot. Copying version 1 into the version 2 slot opened an approval wait for a false upgrade.

**Practice.** Decode both artifacts through the registered Codec. Check each definition's version against its slot before you save its hash or open a wait.

**Check.** The [rollout fixture](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) copies the valid rollback document into the candidate path. It observes the version error, zero rollout or Loom records, and the original worker still serving. All three Agent Operations tests passed.

## 86. Declare incident specialists in the agent topology

**Finding.** The scenario started both specialists independently. The incident path exercised Signal routing and Flow map, but did not prove that the coordinator owns the specialists' lifetime.

**Practice.** Declare stable members in the agent topology. Observe those activations after the parent starts. Remove the retired member by slot and verify that the other member stays active.

**Check.** The [handover fixture](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario_test.exs) observes both declared specialists, retires the gateway member, and confirms that the parent still owns the database specialist. The replacement reports through the same signal flow. The fixture passed. [LAB-EDGE-021](plans/jido-sharp-edge-backlog.md#lab-edge-021--topology-guides-reference-removed-agentserver-functions) records the SDK guide mismatch.

## 87. Resolve a renewed connector lease from a trusted credential store

**Finding.** The rotation scenario sent the renewed credential with the execution options. It could pass without checking the native resolver's operation and target.

**Practice.** Put a credential reference and a resolver in trusted Connect context. Check the tenant, actor, connection, operation, and parsed target before resolving the lease. Keep lease material out of the signal and evidence.

**Check.** The [rotation fixture](../lib/jido_lab/journeys/agent_operations/cases/rotate_connector_lease/scenario_test.exs) previously had no resolution to observe. It now records one resolver call for the GitHub repository read on the west connection. The provider receives the renewed fixture token. The east job and the original wait stay intact. The case passed.

## 88. Retain the completed signal evidence if cleanup raises

**Finding.** A cleanup exception escaped the runner after a successful turn. The Workbench caller could lose the completed step and its trace.

**Practice.** Run cleanup once. Report a cleanup failure with its source, preserve earlier evidence, and keep the overall verdict failed. Use an exception type and source location in place of the exception message.

**Check.** The [runner test](../test/jido_lab/run_test.exs) sends a signal that reads the saved revision. Cleanup stops the fixture agent and raises. The runner returns the committed trace and the observed revision with a separate failed cleanup row. All 18 runner and Workbench tests passed.

## 89. Decode browser approval input through Jidoka UI

**Finding.** The shared approval panel built an Interaction from trusted values. Its normal fixture path skipped the browser parameter decoder and did not exercise a submitted value that tried to replace the plan.

**Practice.** Decode the revision and values with the public UI Interaction API. Keep the plan in the trusted action input. Require the UI route to reject extra client values before it creates an agent signal.

**Check.** The [Docs review fixture](../lib/jido_lab/journeys/document_work/cases/concurrent_review/scenario_test.exs) submits a different plan through browser parameters and observes the UI refusal. The ordinary submission keeps the stored plan and the existing provider checks still pass. All eight Document Work tests passed.

## 90. Deliver a specialist report through a declared topology connection

**Finding.** The Flow collected specialist replies. The fixture then sent the database report back to the coordinator itself, so it could pass without any delivery from the member.

**Practice.** Emit the report from the specialist's committed turn. Declare its destination in the coordinator's topology. After the collection reply, wait for the saved report with the matching revision and payload.

**Check.** The [handover fixture](../lib/jido_lab/journeys/incident_response/cases/transfer_active_incident/scenario_test.exs) observes the initial database report in Ash after its connected delivery. The old gateway report stays delayed. After transfer the same connection delivers the new database revision. The case passed.

## 91. Take a check verdict from Shell completion evidence

**Finding.** A caller claimed exit status zero after a real Shell command failed. The lifecycle Action saw an idle session and wrote a passing report.

**Practice.** Use the completion signal to select the check. Observe the terminal event on the bound Shell session. Send that observed result through trusted call context with the check ID and session. Write a passing report only after the matching success event.

**Check.** The [Shell cancellation fixture](../lib/jido_lab/journeys/coding_agent/cases/req_llm_cancel_check/scenario_test.exs) observes a real failed read through Shell and then delivers a claimed success. The old code marks it passed. The new code records the failure, leaves the report absent, and accepts the next genuine Shell success. The case passed.

## 92. Resume an open worker turn through its matching readiness signal

**Finding.** The rollout verified cancellation of a waiting probe. It did not exercise the normal resolution path or the runtime's replay contract for an accepted wait input.

**Practice.** Put the request ID in the Flow wait matcher. Deliver readiness through the worker's stable address. Observe the original turn ID and compare the saved outcome on an exact replay.

**Check.** The [rollout fixture](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) confirms that a different request leaves the same wait open. The matching readiness signal commits the original turn. Reusing the exact signal returns that result, while changing its payload under the same ID returns the native conflict. Both rollout tests passed.

## 93. Keep the edit and review in one Harness session

**Finding.** Both Software Delivery cases used detached Harness runs. The saved job did not prove that a second provider turn could review the proposed bytes in the same checkout and session.

**Practice.** Give a multi-turn edit a caller-owned Harness Session. Verify each terminal result against its session and turn ID. Check the checkout between turns and keep the session and turn IDs with the durable artifact.

**Check.** The [saved-job fixture](../lib/jido_lab/journeys/software_delivery/cases/recover_saved_job/scenario_test.exs) records distinct edit and review turns in one local ACP session. SQLite retains the review turn across restart and the session is pruned. The branch and extra-file rejection checks and the separate detached-run case still pass. All seven Software Delivery tests passed.

## 94. Validate patch paths before the first Realm write

**Finding.** A patch with a valid first edit and a malformed second path wrote the first file and then rolled it back. Realm only saw the invalid path when the Action reached that edit.

**Practice.** Validate every path with the Realm workspace path predicate before applying any edits. Keep revision and rollback checks for changes that can occur after validation.

**Check.** The [patch set fixture](../lib/jido_lab/journeys/coding_agent/cases/req_llm_multi_file_conflict/scenario_test.exs) supplies a dot segment after a valid edit. Before the fix it receives a rollback receipt. It now receives a validation error and matches the original Realm snapshot. The stale-revision case still restores its partial write and preserves the host edit. The case passed.

## 95. Recover a Realm check after a real caller and activation change

**Finding.** The check case discarded a reply after a synchronous call. It did not prove that releasing the caller handle or replacing the agent leaves the Realm result available.

**Practice.** Submit the signal and abandon its caller handle. Read the result with the public Realm status API under the original command grant. Reattach the same Realm to a new activation and use the original request ID.

**Check.** The [Realm recovery fixture](../lib/jido_lab/journeys/coding_agent/cases/req_llm_recover_check_reply/scenario_test.exs) observes one completed Lua check after abandonment. It replaces the running agent and retrieves the same result. A changed request under that ID is rejected. The independent file counter stays at one. The case passed.

## 96. Preserve the incoming signal trace through the Workbench call

**Finding.** Trace capture replaced a valid incoming trace with the run trace. The Workbench step and the agent reply could no longer be correlated with the caller's trace.

**Practice.** Read the trace through the Signal context API. Create a capture span under that trace, or under the run trace when the signal has none. Use the actual capture span to select telemetry events.

**Check.** The [runner test](../test/jido_lab/run_test.exs) sends a signal with a valid incoming trace to a live agent. The original trace ID, flags, and trace state reach the reply. The capture has its own span and the expected parent, and it still records the Action. All nine runner tests passed.

## 97. Observe a native worker Flow deadline

**Finding.** The rollout resolved waits with external signals and cancellation. It did not show that Jido could complete a waiting worker turn when its own timer fires.

**Practice.** Declare the deadline in the Flow. Capture the stored deadline from the waiting result. Read the matching terminal result by address, acknowledge it, and check admission for the next signal.

**Check.** The [rollout fixture](../lib/jido_lab/journeys/agent_operations/cases/rollback_worker_rollout/scenario_test.exs) submits a probe without a readiness signal. The native timer commits the same turn and returns the stored deadline. A subsequent probe succeeds after acknowledgement. Both rollout tests passed.

## 98. Confirm a GitHub draft by reading its provider head

**Finding.** The draft action returned a pull request number with no draft flag or head commit. The agent reported publication even if the provider held a different commit.

**Practice.** Retain the number from the create receipt. Read that pull request through Connect. Confirm the draft flag and repository, branch, and commit before marking it published. When confirmation fails, use the saved number for the next read.

**Check.** The [draft fixture](../lib/jido_lab/journeys/coding_agent/cases/req_llm_publish_draft/scenario_test.exs) supplies an earlier provider head. The old route reports publication. The new route leaves the result unconfirmed, then reads and confirms the corrected head under the same number. The recorded requests show one create. All seven draft and issue-to-draft tests passed.

## 99. Bound evidence lookup when the connector listing stays incomplete

**Finding.** Each incomplete GitHub issue page caused another provider request. The evidence route had no finite read budget if the listing kept returning full pages.

**Practice.** Follow the provider's completion metadata up to a fixed read limit. Report an incomplete search separately from a complete search with no matching issue. Leave the Realm copy and Memory empty in both cases.

**Check.** The [conversation test](../lib/jido_lab/journeys/team_communication/cases/withdraw_evidence/scenario_test.exs) supplies six full pages without the requested issue. The old route reads a seventh page. The new route stops after five, reports the limit, and saves no evidence. The ordinary second-page lookup still passes. All four Team Communication tests passed.

## 100. Reject a newer checkpoint based on a stale agent snapshot

**Finding.** The pending approval case tested successful checkpoint saves. It had no check for a stale writer whose proposed revision was higher than the current one.

**Practice.** Carry the revision returned by the checkpoint read into the next save as its expected revision. Verify that a stale writer cannot change the saved decision, even when its proposed revision is higher.

**Check.** The [approval recovery case](../lib/jido_lab/journeys/coding_agent/cases/req_llm_resume_approval/scenario_test.exs) restores revision one. The approved patch is recorded at revision two. The File Store rejects a proposed revision three based on revision one. An independent read still shows the applied decision at revision two, and the approval replay leaves the Realm file unchanged. The case passed.

## Checkpoint 100

Reviewed all 30 runnable cases in 10 journeys against the signal boundary,
independent observation, and replay practices. Updated the
[scenario instructions](../lib/jido_lab/journeys/AGENTS.md) and
[coverage map](integration-journey-map.md) with the topology, waiting turn,
provider read, Harness review, and checkpoint rules. The shared runner
now keeps incoming Signal trace identity and reports cleanup errors or
all-skipped verification as failed checks.

Applied the independent Realm read to the saved Harness job's review turn.
A fixture that changes README during review previously saved the altered
artifact. The case now rejects that change, restores the original file,
and leaves the artifact and job absent. Applied the expired credential
fixture rule to lease rotation. The case uses a controlled expiration
timestamp and verifies that the rejected request produces no provider I/O.

All 29 default catalog fixtures passed. ExUnit passed 88 tests with two
tagged exclusions. The named Realm stress test passed separately in local
Docker. Live inference was excluded. Formatting, diff checks, all 100
practice records, and all 30 runnable case guides and test tags passed.
The [upstream backlog](plans/jido-sharp-edge-backlog.md) records package
findings and the available reproductions.

## Cross-journey application

The [catalog test](../test/jido_lab/catalog_test.exs) runs the default
Workbench input through every offline case and checks completion and
cleanup. The named Docker Realm case has a separate stress test.

| Journey | Evidence reviewed |
| --- | --- |
| Agent Operations | Match the worker address and waiting turn across replacement. Check the typed lease error and zero additional provider calls. |
| Coding Agent | Read Realm bytes and revisions independently. Match Shell completion and GitHub draft head to the checked work. |
| Content Publishing | Confirm removal in the Telegram journal before saving a retraction. Check replay and source revocation. |
| Document Work | Use the Docs client's normalized body, check typed revision refusal and lost reply, and re-read the accepted revision. |
| Incident Response | Check specialist reports at the receiving agent and reject reports for an older owner or revision. |
| Planning and Monitoring | Check the typed Calendar error after an accepted write. Recover the reservation and verify one provider event for the winner. |
| Software Delivery | Re-read the reviewed artifact and recover the same approved draft through a provider lookup. |
| Support Operations | Check actor and case ownership before escalation. Verify the linked issue and zero new issues on replay. |
| Team Communication | Check the typed revoked-grant result, the retained Realm copy, scoped Memory, and isolated control conversation. |
| Work Systems | Read the saved cell, current budget, and original Loom wait across worker restart and replay. |

The [Docs client check](../test/jido_lab/connect_regression_test.exs)
reads a synthetic provider body through the default client and checks the
approved batch write at the HTTP boundary. The review scenario projects
paragraph text runs and observes provider insertion before the final newline.
