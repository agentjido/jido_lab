# Calendar scheduling bot

A Jido agent receives a fixture Slack message. Google Calendar Connect
finds the shared 30-minute opening across three calendars. Jido Chat
posts the proposal in the source thread.

## Expected result

Only the requesting Slack user can approve in that thread. The agent
checks availability again before it creates an event. Replayed approval
does not create a second event. If a calendar has changed, the agent
records the conflict and creates no event.

## Run and verify

The example uses fixture Slack and Calendar clients and a scripted model
review. It uses no live accounts. Use **Run example** in the Lab for the two
approval cases.

```sh
mix test lib/jido_lab/scenarios/customer_coordination/examples/calendar_scheduling_bot
```
