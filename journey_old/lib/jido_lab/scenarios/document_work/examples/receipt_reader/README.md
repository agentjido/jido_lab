# Receipt reader

A Jido agent sends two synthetic receipt images to a scripted inference
client. The client provides structured fields. The agent validates the
merchant, date, currency, and total in cents.

## Expected result

The scorer compares all eight fields with the fixture answers. It shows
four matches for each receipt. An incomplete model response fails
validation before it can enter the scorer.

## Run and verify

Open `/workbench/receipt-reader`. The inference fixture accepts the PNG
bytes and returns a stored response for each image. The suite measures
the simulated response and validation path.

```sh
mix test lib/jido_lab/scenarios/document_work/examples/receipt_reader
```
