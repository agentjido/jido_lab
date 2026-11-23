# Email triage

A Jido agent lists a fixture Gmail inbox, reads subject headers, and
applies one priority label per message through Jido Connect.

## Expected result

Four messages get a label. The example classifier uses an explicit
subject prefix. The answer key counts one missed urgent request whose
subject has a deadline and no prefix. A connection with metadata scope
cannot make any label changes.

## Run and verify

Open `/workbench/email-triage` and select **Run example**. A scripted model
reviews the fixture results. No Gmail account is required.

```sh
mix test lib/jido_lab/scenarios/customer_coordination/examples/email_triage
```
