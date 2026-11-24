# Withdraw remembered evidence

Index source evidence through Jido Connect and keep a copy in Realm. The
fixture finds the source on page two. A listing that stays incomplete at
the read limit leaves the Realm copy and the Memory record absent. Use a
Telegram question to read it through the Jido Memory collection. Stop the
first conversation agent and revoke its Ash grant. Keep its stale index entry
to check that access stops before index cleanup.
Index a new source revision for the second conversation. Restart the first
agent and replay its question through the Chat connection.

The first recall and response inputs contain zero records. Its rebuilt Jido
UI view and Telegram reply show that there is no current evidence. A direct
request for the original Realm copy fails under the current grant. The
second conversation receives its own current source once.

The fixture uses an independent Jido Memory ETS owner, a local Realm, SQLite
grants, and GitHub and Telegram transports. A fixed response function uses
only the current recall inputs. Live use would supply a trusted grant feed,
a persistent scoped memory store, a GitHub connection with read access,
and a Telegram bot bound to the two rooms.

```sh
mix test lib/jido_lab/journeys/team_communication/cases/withdraw_evidence
```
