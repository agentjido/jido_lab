# Explain a revenue change with a verified chart

A Jido agent queries eighteen months of subscription revenue from a
read-only Postgres transaction. A scripted model returns the points and
the changes behind the last month's increase. The grader checks the
chart against a separate SQL ledger query.

## Expected result

The chart shows every month from January 2025 through June 2026. Revenue
rose by 20,000 cents between May and June 2026. Expansion added 50,000
cents and Legacy ended, removing 30,000 cents. One chart block represents
5,000 cents. The grader rejects a wrong period label or value and a wrong
revenue change. Postgres rejects the write probe.

## Run and verify

After `mix setup`, open `/workbench/eve-data-analyst-template`. The fixture
runs Postgres locally through PGlite with no database credentials. The
model response is scripted.

```sh
mix test lib/jido_lab/scenarios/eve_templates/eve_data_analyst_template
```
