# Take an issue to a review-ready draft PR

Send a seeded GitHub issue to the Coding Agent. The agent proposes the
ReqLLM fix for the current Realm revision. The first check runs the fixed
ExUnit suite against the broken baseline, and publication stops with
zero connector calls.

The fixture advances the source. The agent rejects the older approval,
proposes the change for the new revision, and applies the current approval.
The scenario records the applied source in local Git and verifies that
the fixed suite passes on that commit. A review of the baseline is stale.
The review of the checked commit authorizes draft publication.

The model returns a structured replacement bound to the observed Realm
revision. The case compares the resulting file digest across application,
check, review, and publication. The Workbench uses a scripted model
unless you select **Live LLM** in the header.

The captured GitHub request names the task, commit, Realm run, and review.
Its head ref resolves to the checked commit. A separate Connect read
confirms the draft and its head commit. Replay returns the original draft,
and the connector create count stays at one.

Open **Trace** below a completed step to see its signal, turn, actions,
Realm or GitHub calls, and full agent reply. The traces share a trace ID
for the run. The Workbench keeps them until you start another run or
leave the page. Evidence shows the checks that determine the verdict.

This case uses local Git, local Elixir, a memory Realm, and a fixture
GitHub transport.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_issue_to_draft
```
