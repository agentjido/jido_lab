# Catch up a Discord thread at the right moment

An agent listens to messages normalized by the Discord adapter. Give it
two decisions, an open question, and unrelated conversation. Then mention
the agent for a recap of that thread.

## Expected result

Ordinary messages produce zero replies. The mention produces one reply
in the original thread. The reply cites all three source messages and
excludes a decision from a second thread. Replay produces no extra reply.

## Run and verify

Open `/workbench/eve-discord-agent-template`. The example uses the
Discord adapter with a local transport and scripted model review.

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/eve_discord_agent_template
```
