# Compare a model council with one model

A Jido agent sends each of two questions to four model workers in one
parallel Flow. A judge receives their answers and selects the most
common answer. A separate route sends the same question to a single
model. Both approaches have a cap of 1000 µUSD per question. The
council divides its cap among the four workers and the judge.

The models report a simulated cost. The agent rejects any result that
exceeds the model's share of the cap. The report includes the sum for
the council, the single model's cost, and the elapsed agent turn time
for each approach. The elapsed times measure these local fixture runs.

## Expected result

For the parts question, the council and the single model both answer
42. For the tank question, the majority and judge answer 65 and the
single model answers 55. An independent answer key marks the council's
second answer incorrect. The scores are 1 of 2 and 2 of 2.

Both approaches report a simulated charge of 1000 µUSD per question.
The scripted models run through Jido's inference client and require no
credentials. The test also lowers the cap and checks the failed turn.

## Run and verify

Open `/workbench/eve-llm-council-template`. Select **Run scenario**. Open
**Test** and select **Run tests** to run the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/research_and_analysis/examples/eve_llm_council_template
```

See the [Eve LLM Council template](https://github.com/vercel/eve/tree/main/apps/templates/eve-llm-council-template)
for the source flow.
