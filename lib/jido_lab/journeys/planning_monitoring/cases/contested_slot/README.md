# Resolve two approvals for one slot

Two Telegram conversations request the same review slot. Route each approval
through Jido UI and deliver both due signals concurrently to separate agents.
An Ash transaction reserves capacity before Jido Connect sends a booking.
The other request uses its existing versioned Loom playbook and waits for
approval of the alternate.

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
