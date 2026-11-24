# Publish a draft PR for a verified commit

The Coding Agent tracks a local Git commit whose source matches its Realm.
The agent runs a host-approved ExUnit check in Realm. The first publication
request stops at the review requirement. The fixture then sends an approved
GitHub review for the same commit.

The next publication signal calls Jido Connect. A local transport captures
the GitHub draft request. The observer resolves its head ref and checks the
commit, Realm run ID, task ID, and review ID. A second Connect action reads
the provider draft and checks its head. If the head differs, publication
stays unconfirmed. A retry reads the same draft number. Replaying a
confirmed result returns the original draft and leaves the create count
at one.

This case needs local Git and Elixir. The GitHub transport runs in-process.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_publish_draft
```
