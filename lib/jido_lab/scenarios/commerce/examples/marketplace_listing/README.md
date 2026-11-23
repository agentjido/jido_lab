# Update an Ash listing through a Jido action

Inspect the listing table and change its price by chat or form.

The listing lives in an in-memory **Ash ETS** table. AshJido generates a
Jido V3 action from the resource declaration. The price form sends a price
signal and chat sends a message signal to the same agent definition. The agent
uses the generated action to update the table. The guided run creates its own
listing and sends a price signal.

## Expected result

The default run stores the proposed price through the generated action.

## Run and verify

Open this example in the Lab workbench at `/workbench/marketplace-listing`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/commerce/examples/marketplace_listing
```
