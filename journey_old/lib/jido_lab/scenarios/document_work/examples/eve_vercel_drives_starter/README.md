# Review a file update from a shared drive snapshot

A Jido agent reads a rollout file from a read-only Realm snapshot.
It drafts a note with the source revision. The fixture drive changes
the rollout from 09:00 UTC to 10:00 UTC while the first snapshot
remains open. The first snapshot still shows the original time.

The host submits the approval for the old draft. The drive compares
the draft's source revision with the live source and rejects the save.
A new snapshot supplies the updated source. The host submits an
approval for the exact new draft. The drive saves it once.

## Expected result

The old draft causes zero writes. The new draft cites the updated
source revision and appears once as `rollout-review.md`. Replaying
its approval causes zero additional writes. The snapshot used for the
review stays read-only and unchanged. A snapshot taken after the save
can read the note.

The shared drive and its snapshots use separate in-memory Realm
stores. The local drive fixture serializes source changes and note
saves. The scripted model reviews the evidence. The default run
requires no provider credentials.

## Run and verify

Open `/workbench/eve-vercel-drives-starter`. Select **Run scenario**. Open
**Test** and select **Run tests** to run the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/document_work/examples/eve_vercel_drives_starter
```

See the [Eve Vercel Drives Starter](https://github.com/vercel/eve/tree/main/apps/templates/eve-vercel-drives-starter)
for the source flow.
