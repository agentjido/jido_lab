# Research brief and notebook

A Jido agent answers three questions about a synthetic ticket study. A
second step asks a scripted model for an analysis script. The agent saves
the script and observations in a file Realm, runs the script, and reads
the SVG. It then runs the saved bytes in a separate Realm.

## Expected result

The brief cites the passages for the eight observations, the six-minute
drop in mean wait, and the restriction to weekday mornings. The grader
detects a wrong value or a citation to the wrong passage.

The notebook generates a Vega bar chart for 18 and 12 minutes. The
grader checks each label and bar width. The replay SVG has the same
bytes as the first SVG. Changing the input changes the figure. An
unexpected script fails before execution.

## Run and verify

Run `mix setup` to install Vega. Open `/workbench/research-reproducibility`.
Use **Reproduce figure** in the interaction view or run both guided checks.
The model uses fixed responses and all files stay local. The run removes
both temporary Realms after reading their outputs.

```sh
mix test lib/jido_lab/scenarios/agents/research_reproducibility
```
