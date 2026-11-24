[
  {"software-delivery", "Software Delivery",
   "Prepare, approve, and recover a checked software delivery.", [],
   [
     {"recover-draft-publication", "Recover draft publication",
      "Reconcile a failed provider reply for an approved commit after the runner restarts.",
      ["lost-publication-reply"]},
     {"recover-saved-coding-job", "Recover a saved coding job",
      "Validate the saved Realm artifact after restart and publish the checked commit.",
      ["recover-saved-coding-job"]}
   ]},
  {"work-systems", "Work Systems",
   "Recover durable work cells and coordinate purchases against a shared budget.", [],
   [
     {"recover-work-cell", "Recover a work cell",
      "Reuse the stored task after a worker stops and apply the current budget.",
      ["recover-stockroom-cell"]},
     {"resume-playbook-approval", "Resume a playbook from UI approval",
      "Reopen the same persisted wait and record one completed approval step.",
      ["resume-playbook-approval"]}
   ]},
  {"content-publishing", "Content Publishing",
   "Stage approved releases and reconcile publication when a source is revoked.", [],
   [
     {"retract-release", "Retract a staged release",
      "Recover a Telegram deletion and block the next announcement after source revocation.",
      ["retract-staged-release"]}
   ]},
  {"agent-operations", "Agent Operations",
   "Check the identity and state of workers during changes to their definitions.", [],
   [
     {"rollback-rollout", "Roll back a worker rollout",
      "Approve, replace, and restore the canary at the same address.",
      ["rollback-worker-rollout"]},
     {"rotate-connector-lease", "Rotate a connector lease",
      "Refresh an expired lease and match delayed receipts to their tenant and run.",
      ["rotate-connector-lease"]}
   ]},
  {"incident-response", "Incident Response",
   "Collect specialist evidence and hand over incidents safely.", [],
   [
     {"transfer-active-incident", "Transfer an active incident",
      "Reject old reports and accept remediation for the new owner's evidence.",
      ["transfer-active-incident"]}
   ]},
  {"team-communication", "Team Communication",
   "Refresh evidence access when an agent returns to a conversation.", [],
   [
     {"withdraw-evidence", "Withdraw remembered evidence",
      "Resume a conversation with current grants and an isolated memory scope.",
      ["withdraw-remembered-evidence"]}
   ]},
  {"planning-monitoring", "Planning and Monitoring",
   "Coordinate approvals and bookings against shared capacity.", [],
   [
     {"contested-slot", "Resolve two approvals for one slot",
      "Reserve shared capacity once and wait for approval of the alternative.",
      ["reserve-contested-slot"]}
   ]},
  {"document-work", "Document Work",
   "Review document changes and preserve edits made in the provider.", [],
   [
     {"reconcile-reviewed-document", "Reconcile a reviewed document",
      "Reject a stale write, merge a review and the provider's change, and approve the new draft.",
      ["reconcile-reviewed-document"]},
     {"recover-chat-attachment", "Recover a Chat attachment import",
      "Resume one pending import after its Realm file was written.", ["recover-chat-attachment"]}
   ]},
  {"support-operations", "Support Operations",
   "Authorize support escalation against the case's current owner.", [],
   [
     {"escalate-after-transfer", "Escalate a case after ownership transfers",
      "Reject old and cross-tenant requests, then publish the new owner's approved evidence.",
      ["escalate-transferred-case"]},
     {"escalate-from-chat", "Escalate a case from an authorized chat",
      "Link one GitHub issue to an authorized Ash case and replay the Chat delivery.",
      ["escalate-authorized-chat"]}
   ]},
  {"coding-agent", "Coding agent",
   "Explore and edit a repository with a Jido agent and Realm file tools.", [],
   [
     {"inspect-a-repository", "Inspect a repository",
      "Find source in Realm and explain its behavior with citations.",
      ["req-llm-inspect", "req-llm-trace-lookup"]},
     {"verify-a-patch", "Make and verify a patch",
      "Apply an issue, protect concurrent edits, and check the observed revision.",
      [
        "req-llm-verified-patch",
        "req-llm-preserve-concurrent-edit",
        "req-llm-fix-regression-test",
        "req-llm-exact-revision-approval",
        "req-llm-named-realm-check",
        "req-llm-multi-file-conflict",
        "req-llm-isolate-tasks",
        "req-llm-recover-check-reply",
        "req-llm-cancel-check",
        "req-llm-resume-approval"
      ]},
     {"review-a-patch", "Review a patch",
      "Review a candidate diff and apply feedback to its exact revision.",
      ["req-llm-review-patch", "req-llm-review-commit"]},
     {"deliver-a-patch", "Deliver a patch",
      "Check a candidate commit, review it, and publish a draft pull request.",
      ["req-llm-publish-draft", "req-llm-issue-to-draft"]}
   ]}
]
