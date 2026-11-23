# Documentation checks

A Jido agent reads a local documentation tree through its file Realm.
It checks relative links between Markdown files and reports missing
labels on fields and images in a local HTML preview.

## Expected result

The agent reports all three missing Markdown destinations with their
source lines. Valid relative links and external destinations produce
no finding. In the HTML preview it reports the unlabeled phone field and
the image without alternative text. It accepts the labeled email field
and decorative image.

## Run and verify

Open `/workbench/documentation-checks` for both checks and a scripted
model review. The link check covers local file destinations. The HTML
check covers explicit labels on the fixture's text fields and images.

```sh
mix test lib/jido_lab/scenarios/review_and_approval/examples/documentation_checks
```
