# Review a connector write

A Jido agent reads a Google Docs revision and prepares a proposed change.
It saves the draft and diff in a local Realm. Jidoka UI presents the draft
and routes approval of the specific revision and prepared action.

## Expected result

Connect rejects a changed payload before calling the fixture provider.
An upstream edit then makes the first reviewed revision stale. The
fixture refuses that write. The next review includes the upstream edit.
The refreshed UI rejects the previous click and one new approval saves
both changes in one revision.

## Run and verify

Open `/workbench/connect-review-write` and select **Run example**. The
scenario uses a fixture Google Docs client and a scripted model review.
It has no live writes.

```sh
mix test lib/jido_lab/scenarios/document_work/examples/connect_review_write
```
