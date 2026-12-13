# Withdraw remembered evidence

Index source evidence through Jido Connect and keep a copy in Realm. The
fixture finds the source on page two. A listing that stays incomplete at
the read limit leaves the Realm copy and the Memory record absent. Use a
Telegram question to read it through the Jido Memory collection. Wait until
scripted Jido AI inference receives the old source, then revoke the Ash grant
before the fixture returns its answer. The Telegram transport must receive
the safe reply and the agent must record its completion. Keep the stale
index entry to check that access stops before index cleanup.

Stop the first agent after the held answer settles.
Index a new source revision for the second conversation. Restart the first
agent and replay its question through the Chat connection.

The revoked conversation sends zero evidence records to the model. Each
answer starts with a fresh Thread, so the original evidence cannot return
through history. The rebuilt Jidoka UI view and Telegram reply show that
there is no current evidence. A direct request for the original Realm copy
fails under the current grant. The second conversation sends only its own
current title and URL to the model and receives one reply.

The fixture uses an independent Jido Memory ETS owner, a local Realm, SQLite
grants, and GitHub and Telegram transports. The model client is fixed to
scripted inference for this case so it can hold the answer at a known point.

```sh
mix test lib/jido_lab/journeys/team_communication/cases/withdraw_evidence
```
