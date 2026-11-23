# Reply once to a replayed Slack mention

A fixture delivers a Slack mention twice and a similar message without a
mention in another channel. The Slack adapter normalizes all deliveries.
The Lab host admits unique addressed deliveries to the Jido agent.

## Expected result

One accepted delivery produces one turn and one reply in its original
thread. The second channel gets no reply.

## Run and verify

Open `/workbench/eve-slack-agent-template` and select **Run example**.
The fixture uses a local Slack transport and a scripted evidence review.

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/eve_slack_agent_template
```
