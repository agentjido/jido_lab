# Escalate a case after ownership transfers

The original owner requests escalation from Telegram and opens a Jidoka UI
approval for the Realm evidence. Transfer ownership and change the case
revision. Replay the original UI approval and Chat delivery. Try the
same Telegram sender ID from another account. The Ash policy gives neither
the original owner nor the other account access to the current case.

The new owner requests escalation, reads the current evidence, and approves
its digest. The fixture records one GitHub issue with the current case ID,
owner, revision, and evidence. Replay returns the existing issue link.

The scripted inference test holds the former owner's Chat tool request
until after the Ash update. The tool rechecks ownership and creates no issue.
The current owner's model tool requests approval. Only the UI signal for
the current Realm digest creates the issue.

The directory and tenant bindings are fixtures. Live setup needs verified
Chat and operator identities, a tenant-scoped case policy and Realm, and a
Connect lease for the approved issue queue.

```sh
mix test lib/jido_lab/journeys/support_operations/cases/transfer_case
```
