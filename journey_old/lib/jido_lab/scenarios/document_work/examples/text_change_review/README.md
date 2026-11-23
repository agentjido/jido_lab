# Review text changes

A Jido agent compares two synthetic agreements by section. It also
checks a supplied translation against a glossary and the placeholders
in its source text. A scripted model reviews both results.

## Expected result

The agreement report finds the changed payment term, the removed notice
section, and the new return section. The unchanged section stays out of
the report. The translation check accepts the corrected version and
lists the glossary error and placeholder differences in the other version.

## Run and verify

Open `/workbench/text-change-review` or run:

```sh
mix test lib/jido_lab/scenarios/document_work/examples/text_change_review
```
