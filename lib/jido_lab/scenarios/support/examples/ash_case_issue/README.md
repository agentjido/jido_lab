# Open a GitHub issue from an Ash case

An Ash case starts open. Its escalation emits an AshJido notification on
a local Jido Signal bus. The Lab dispatches that notification to a new
agent, which opens a fixture issue through Jido Connect and stores the
issue number on the case.

## Expected result

Opening a case sends no eligible-case notification. Escalation sends one.
The fixture sees one issue creation. A replacement agent receives the
same notification and reads the existing issue number from Ash.

The example tests replay after a successful write and link. It uses an
isolated bus, an in-memory Ash data layer, and a scripted model review.

## Run and verify

Open `/workbench/ash-case-issue` and select **Run example**.

```sh
mix test lib/jido_lab/scenarios/support/examples/ash_case_issue
```
