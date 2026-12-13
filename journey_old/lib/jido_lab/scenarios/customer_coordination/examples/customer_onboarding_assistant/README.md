# Customer onboarding assistant

A Jido agent reads a fixture HubSpot order and writes its checklist to
a Google Docs draft. Ash stores the source revision and draft ID. A
Jidoka UI action approves the current draft for a Slack handoff.

## Expected result

The order changes from 10 to 14 seats after the first review. The first
approval creates no approval record or Slack post. The agent creates
a fresh draft from the changed order. The new UI approval uses the
generated AshJido action and sends one Slack handoff with the updated
checklist and draft reference. Replay adds no post.

## Run and verify

Open `/workbench/customer-onboarding-assistant` and select **Run example**.
The provider clients and the model review use scripted fixtures.

```sh
mix test lib/jido_lab/scenarios/customer_coordination/examples/customer_onboarding_assistant
```
