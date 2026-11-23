# Run a shared shopping line for two shoppers

Two shoppers use the same Telegram bot in separate direct messages.
Jido Chat normalizes each update. The agent uses the sender ID to select
the cart and price watch. Each shopper sees only their own records.

The first shopper receives a checkout ID and total. The second shopper
tries to approve that checkout. The agent denies the attempt. The first
shopper approves and replays the same update. The local payment service
records one charge for the first shopper at the reviewed total.

The first shopper requests refunds for the new order and an expired order.
The expired order fails the fixture's 30-day rule. The second shopper
cannot request a refund for the first shopper's order. The eligible
refund remains pending until the host sends a separate support approval
signal with a support role in the call context. Replaying the approval
returns the same refund receipt.

## Expected result

The payment ledger records one charge and one refund, both for the
correct shopper and amount. It records zero refund attempts for the
expired order. The Telegram transport, payment service, support role,
and model review all use local fixtures.

## Run and verify

Open `/workbench/eve-commerce-platform-template`. Select **Run scenario**.
Open **Test** and select **Run tests** to run the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/commerce/examples/eve_commerce_platform_template
```

This Lab scenario adapts the shared shopper flow from the
[Eve commerce template](https://github.com/vercel/eve/tree/main/apps/templates/eve-commerce-platform-template).
