# Spreadsheet analyst

Ask a Jido agent for ten monthly revenue values from a local workbook.
The agent opens the worksheet and returns each numeric value with its cell
reference. A scripted model reviews the result.

## Expected result

All ten values match the reference cells. An empty or nonnumeric cell
cannot supply an answer. The workbook is a synthetic XLSX file with
static numeric data.

## Run and verify

Open `/workbench/spreadsheet-analyst` or run:

```sh
mix test lib/jido_lab/scenarios/document_work/examples/spreadsheet_analyst
```
