# Invoice approval

The agent submits a revision from a Jidoka UI approval surface to an AshJido
Action. The invoice and its bill details share one Ash record. One update
checks the reviewed revision and order total and assigns the sole bill ID.

## Expected result

The unmatched invoice and an approval for the old revision produce no
bill. The approved revision records one bill at the corrected total.
Replay preserves the same bill ID and amount.

A second fixture starts the request in Telegram. The host maps the sender
and the UI account to the same owner. A different linked account cannot
approve the request. The first approval advances the requested revision
once.

## Run and verify

Open `/workbench/invoice-approval` to see the fixture review and scripted
model response. The default test uses the Ash ETS data layer.

```sh
mix test lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval
```
