# Support queue monitor

A Jido agent refreshes a support queue through the Zendesk Connect
provider and displays the ticket counts in Jidoka UI. The fixture succeeds
first and returns an error on the next refresh.

## Expected result

The first refresh shows two open tickets and one pending ticket. The
next refresh displays an error and keeps both counts and the last
successful time. A scripted model reviews the two surfaces.

## Run and verify

Open `/workbench/support-queue-monitor`. The provider uses a local
client fixture.

```sh
mix test lib/jido_lab/scenarios/support/examples/support_queue_monitor
```
