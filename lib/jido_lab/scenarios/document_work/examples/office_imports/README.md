# Normalize office imports

Send a tab-separated export and forwarded meeting notices to a Jido
agent. The agent trims the table values and converts the dates, counts,
and flags to application types. It converts each notice's numeric
time-zone offset to UTC.

## Expected result

Two table rows contain the expected date, integer, and Boolean values.
A nonnumeric count fails with its row number. The three meeting notices
resolve to exact UTC times, including one on the next day. A notice
without an explicit offset fails. A scripted model reviews both outputs.

## Run and verify

Open `/workbench/office-imports` or run:

```sh
mix test lib/jido_lab/scenarios/document_work/examples/office_imports
```
