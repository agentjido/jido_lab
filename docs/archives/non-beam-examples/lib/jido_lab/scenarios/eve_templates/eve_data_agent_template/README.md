# Answer business questions from dbt models

A Jido agent gives a scripted model the dbt model descriptions and
twenty questions about customers, orders, and payments. The model selects
a metric for each question. The agent loads the three dbt model SQL files
as DuckDB views and runs the approved metric queries in read-only mode.
The grader uses separate SQL over the raw fixture tables.

## Expected result

The fixture reports 18 correct answers out of 20. It lists one answer
that uses the wrong model and one that uses the right model with the wrong
metric. It rejects a write probe and checks that the database file has the
same digest afterward. A second test checks all twenty answers with the
correct metric choices.

## Run and verify

After `mix setup`, open `/workbench/eve-data-agent-template`. DuckDB runs
locally. The Lab loads the dbt view definitions directly and uses a
scripted inference response for metric selection.

```sh
mix test lib/jido_lab/scenarios/eve_templates/eve_data_agent_template
```
