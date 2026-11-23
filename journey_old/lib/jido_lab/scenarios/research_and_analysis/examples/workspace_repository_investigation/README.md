# Collect evidence from a sample repository

An agent reads a small Elixir corpus and a local unified diff from a file
Realm. Ask it where exported functions are defined. Then use the diff to
draft a release note from new user-visible behavior in the usage guide.
Search the local guides and check each result's citation.

## Expected result

The guide answers both questions with the exact file and line. An unknown
function produces a failure with the missing name. The changelog includes
both user-visible changes and excludes a removed feature and an internal
log change. Search finds both articles that mention CSV export and cites
the matching file and line for each. A query with no matches returns no
citations. The scripted model reviews the evidence.

## Run and verify

Open `/workbench/workspace-repository-investigation` and run it with the
default fixture, or run:

```sh
mix test lib/jido_lab/scenarios/research_and_analysis/examples/workspace_repository_investigation
```
