# Duplicate issue finder

Send two new issue titles to a Jido agent with a fixed issue corpus. The
agent ranks existing titles by their shared words and returns at most five
matching issues for each request. A scripted model reviews the result.

## Expected result

All four labeled duplicates appear among the first five results for
their related issue. The strongest matches appear first. An unrelated
query returns an empty list.

## Run and verify

Open `/workbench/duplicate-issue-finder` or run:

```sh
mix test lib/jido_lab/scenarios/support/examples/duplicate_issue_finder
```
