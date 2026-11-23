# Agent documentation reader

A standalone Jido agent reads a local Markdown summary of the Rat Stack
tool guide. It sends the guide and each question to a scripted model through
the Jido inference client. The model returns a tool, its arguments, and a
source URL. The agent compares each field with the reference answer.

## Expected result

The five plans select `search`, `read`, `backlinks`, `neighbors`, and `path`.
Each plan has the exact arguments and links to the documented source.
The grader identifies a wrong tool, a missing argument, and an unrelated link.

## Run and verify

Open `/workbench/agent-documentation-reader` and select **Run scenario**.
The example checks plans against the offline guide. It makes no calls to
Rat Stack. [Public tool guide](https://ratstack.sh/llms.txt)

```sh
mix test lib/jido_lab/scenarios/research_and_analysis/examples/documentation_reader
```
