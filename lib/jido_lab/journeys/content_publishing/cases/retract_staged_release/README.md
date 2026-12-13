# Retract a staged release after source revocation

Read a release through Jido Connect. Scripted inference drafts an
announcement for the source digest. Store the draft in Realm and approve
its own digest through Jidoka UI. A change to either input requires a newly
staged draft and approval. The Loom playbook permits the first
Telegram announcement and holds the second until the agent checks the
source again.

In **revoke**, the provider removes the release. The Chat fixture deletes
the first message and loses the reply. Restart the agent and SQLite
connection. Recover the original message ID and confirm deletion through
the Chat adapter. The second destination receives zero messages.

In **retain**, the source remains valid and both destinations receive the
approved manifest. Replay after restart leaves one message per destination.

The offline run uses real package calls with fixture transports. A live run
needs a source connection, a Telegram client with delete permission, and
two dedicated rooms. Keep the approved digest and destination IDs fixed
for the run.

```sh
mix test lib/jido_lab/journeys/content_publishing/cases/retract_staged_release
```
