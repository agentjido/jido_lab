# Deliver a scheduled release brief in Slack

A fixture Slack user schedules a weekly release brief. The test clock
advances to one release occurrence. Before delivery, the Docs fixture
revokes one source and a second user requests the same brief in another
channel.

The news radar uses a second test clock and a fixed headline feed. It
advances five-minute windows with the Jido Timer occurrence calculator.
The clock repeats one time, jumps past two due windows, then sends an older
time. The radar agent tracks each completed window and each published alert ID.

## Expected result

The first schedule stays in effect. The agent reads GitHub and Docs with
the requester's identity at the due time. It cites the authorized date
and issue, saves one file in a Realm, and posts the same text once in
the original Slack thread. Replaying the due signal adds no file or post.

The radar posts three alerts to fixture Slack. Two arrive together after
the clock jump, each with its original due time. Replayed clock times,
duplicate feed items, and ineligible or future headlines add no posts.
The workbench counts missed, duplicate, and unexpected alerts from the
recorded Slack posts. The host sends the test clock ticks and publishes
the replies after each agent turn commits.

## Run and verify

Open `/workbench/slack-company-brain-template`. Select **Start run**, then
**Run remaining steps**. The scenario uses fixture providers and a
scripted evidence review. Select **Verify**, then **Verify example** to
run the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/slack_company_brain_template
```
