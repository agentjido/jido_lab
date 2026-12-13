# Turn a Slack thread into a coding session

A Jido agent receives a fixture Slack mention, checks the referenced
GitHub issue with Connect, and selects a fixture repository. The host
creates a branch on a disposable file Realm for a Harness ACP session.

## Expected result

The baseline test fails. A reference to an absent issue is rejected.
The ACP fixture edits the README. The Lab commits that edit, runs the
fixed test from the clean working tree, and confirms that HEAD stays
the same. The Jidoka UI surface shows the branch, the diff, and the
passing test on that one commit. The sibling repository has the same
commit and checksum and no working tree changes.

## Run and verify

Open `/workbench/eve-coding-agent-template` and select **Run example**.
The fixture uses local Git, Elixir ACP, and a scripted model review.

```sh
mix test lib/jido_lab/scenarios/software_delivery/examples/eve_coding_agent_template
```
