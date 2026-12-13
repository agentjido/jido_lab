# Resolve two approvals for one slot

Two Telegram conversations request the same review slot. Route each approval
through Jidoka UI and deliver both due signals concurrently to separate agents.
An Ash transaction reserves capacity before Jido Connect sends a booking.
The other request uses a scripted model tool to read the available alternate
through Jido Connect. The typed proposal must match the exact window from
Calendar before the existing Loom playbook waits for a new approval.

The first slot has one reservation and one Calendar event. The original
approval cannot book the alternate. Approve it, book it, and replay both due
signals. The provider still has two events and each Telegram room receives
the receipt for its own request.

The fixture replaces the Calendar client and Telegram transport. Live setup
needs a Calendar lease, a calendar that permits event creation, and Chat
bindings for the approved rooms. Set First Calendar reply to `lost` to
replace the worker after Calendar accepts the event. The replacement reads
the existing event by its stable ID and saves its receipt.

```sh
mix test lib/jido_lab/journeys/planning_monitoring/cases/contested_slot
```
