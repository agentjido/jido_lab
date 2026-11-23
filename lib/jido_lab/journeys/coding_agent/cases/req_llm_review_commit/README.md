# Process review feedback for the right commit

Jido Connect normalizes two seeded GitHub review comments on the same pull
request. Both report the latest pull request head. Each comment names the
commit that it reviews. The Workbench sends the normalized comment as a
`coding.review.comment` signal to the Coding Agent.

The first comment names the older commit. The Realm source and revision
stay the same. The second comment names the current commit and causes
one approved line change. Independent Git and Realm reads verify the
commit, changed line, and new file revision.

This case uses local Git and an in-memory Realm.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_review_commit
```
