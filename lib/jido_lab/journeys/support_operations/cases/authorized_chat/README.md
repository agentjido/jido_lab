# Escalate a case from an authorized chat

Deliver an escalation from another Telegram account and from the case owner.
Resolve each external identity through the Jido Chat plugin. The Ash policy
admits the owner. The agent links one issue through Jido Connect for a case
whose policy permits escalation by its owner.

Restart the agent and replay the original delivery. The issue request, Ash
link, and final reply name the same case. The fixture sees one new issue
throughout the run.

Live setup needs a verified Chat identity directory and a Connect lease for
the support repository. The host supplies the authenticated actor when it
forwards the recorded request for publication.

```sh
mix test lib/jido_lab/journeys/support_operations/cases/authorized_chat
```
