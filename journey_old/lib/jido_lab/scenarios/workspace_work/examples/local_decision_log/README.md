# Build a decision log in two Realms

Give a Jido agent three dated notes. Each line contains one `topic=value`
entry. Later notes replace earlier decisions for the same topic. The agent
writes a sorted log with the source filename for each active decision.
Then it reads a meeting transcript and lists the agreed tasks, owners, and
due dates. It skips proposals.

The agent then checks a delivery proposal against the active decision. The
fixture host supplies the reviewer identity in trusted call context. The
agent checks that identity and the cited source before it adds a revision.
It uses the new note to authorize the dispatch.

## Expected result

The guided run binds the same agent to a Local directory and a Memory store.
It reads the result back from each Realm and compares the files. A scripted
model response illustrates evidence review. ExUnit checks the exact decisions,
citations, and follow-up list. It also checks a malformed note in both
backends and a task with an invalid due date. Both backends preserve the
original Thursday decision when a Friday proposal conflicts with it. An
unauthorized revision and a stale revision produce no changes. An authorized
revision adds the Friday decision and one dispatch file that cites it.

## Run and verify

Open `/workbench/local-decision-log` and run the default example. Select
**Verify example** or run:

```sh
mix test lib/jido_lab/scenarios/workspace_work/examples/local_decision_log
```

[Team decision memory discussion](https://github.com/vercel/eve/discussions/907).
