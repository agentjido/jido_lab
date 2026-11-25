# Escalate a case from an authorized chat

Send Telegram requests from another account and from the case owner. The
Jido Chat plugin resolves each external identity. Scripted Jido AI
inference requests the escalation tool inside the Chat turn. The tool uses
the verified Chat identity and the case assigned to that agent. A request
from the other account and a tool request for another case both produce
zero GitHub writes. The allowed tool call links one issue through Jido Connect.

Restart the agent and replay the original delivery. The tool returns the
existing receipt. Its result, the Ash link, and the GitHub request name the
same case. The provider fixture receives one create request across both turns.

This case uses scripted inference and a local GitHub transport fixture.

```sh
mix test lib/jido_lab/journeys/support_operations/cases/authorized_chat
```
