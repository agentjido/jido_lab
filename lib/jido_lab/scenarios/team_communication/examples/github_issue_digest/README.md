# GitHub issue digest

A Jido agent asks the GitHub Connect provider for open issues. The Lab
supplies a scoped fixture connection and a local GitHub client. The agent
renders the issue numbers, titles, and source links.

## Expected result

One provider call returns two cited issues. The same request with a
connection that lacks repository scope produces no provider calls.
A scripted model reviews the digest.

## Run and verify

Open `/workbench/github-issue-digest` or run:

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/github_issue_digest
```
