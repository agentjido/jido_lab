# Sort tickets and review a correction

A Jido agent assigns labels to six support tickets. Jidoka UI projects the
committed state into a review surface. The default run submits one fixture
correction through the surface action and renders the next committed
revision. A second use of the old interaction fails the revision check.

## Expected result

The agent uses fixed classification rules. A scripted model response
illustrates evidence review. ExUnit checks all six initial labels and proves
that only ticket 6 changes. The test also checks that the rejected stale
interaction leaves the updated state and revision intact.

## Run and verify

Open `/workbench/ticket-sorter` and run the default example. Select
**Verify example** or run:

```sh
mix test lib/jido_lab/scenarios/support/examples/ticket_sorter
```
