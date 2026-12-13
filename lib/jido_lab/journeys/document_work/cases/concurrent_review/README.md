# Reconcile a reviewed document

Scripted inference proposes a typed append for the provider revision it
received. The agent checks the append against the review comment before
it prepares the Connect action. The stale action produces no accepted
write. A new model request, plan, and approval bind the reconciled draft.

Capture a Telegram review comment and stage a draft in Realm. Change the
provider title and delay the change notice. Submit the first Jidoka UI approval.
Google Docs rejects the Connect write because its required revision is old.
Deliver the change notice, rebuild the draft with both edits, and approve the
new digest.

The provider accepts one write against its current revision. An independent
read matches the Realm bytes and Ash records the resulting provider revision.
Replay of the change notice adds zero writes.

Live setup needs a document ID, a scoped Google Docs lease, an authorized
Chat reviewer, and authenticated revision notices. The same Connect input
uses the provider's required-revision write control.

Staging saves the prepared Connect action. The UI approves its exact ID
with the digest and revision. Rebuilding the draft creates a new plan.

```sh
mix test lib/jido_lab/journeys/document_work/cases/concurrent_review
```
