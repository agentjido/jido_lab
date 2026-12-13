# Render structured search results as cards

The Jido agent searches a fixed article index. Jidoka UI validates the three
matching results and renders one card for each. Each link opens an article
preview on the same page.

## Expected result

The cards show all three expected titles and destinations. A result with
a missing destination produces a validation message and no cards.

## Run and verify

Open `/workbench/eve-tanstack-start-template` and select **Interactive**
to use the links and try the invalid fixture. The Lab uses its LiveView
host and a scripted evidence review.

```sh
mix test lib/jido_lab/scenarios/research_and_analysis/examples/eve_tanstack_start_template
```
