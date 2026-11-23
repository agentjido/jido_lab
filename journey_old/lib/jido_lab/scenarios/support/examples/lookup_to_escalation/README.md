# Follow a support case from Telegram to engineering

Look up an Ash case through Telegram. Escalate that same case and send the
resulting notification to the running Support agent.

## Expected result

The owner gets the case details in Telegram. The agent creates one fixture
GitHub issue, records its number on the original case, and gives engineering
the original case ID.

## Run and test

Select **Run scenario** in the Workbench. Run the ExUnit check from the Lab root.

```sh
mix test lib/jido_lab/scenarios/support/examples/lookup_to_escalation
```
