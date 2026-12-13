# Recover a factory after a lost publication reply

Submit a Telegram issue, run a Harness worker in a local Realm, and check the
resulting Git commit. Approve that commit with a Jidoka UI Intent that resumes a
versioned Loom run. Use Jido Connect to request a draft pull request. The
GitHub fixture returns a failed reply after it creates the draft. Stop the
agent and close the database connection, then restart both. Replay the issue
and approval and recover the existing draft.

Select **before-create** to run the companion check. The first request fails
before creation. Recovery creates one draft for the approved commit.

The fixture verifies the original Ash job and Loom run IDs, one completed
approval and check, the checked and reviewed commit, one draft, and one reply
to the source conversation. The GitHub and Telegram fixture journal stays
outside the stopped agent and database connection.

The run needs Git and Elixir on the local PATH. It uses a temporary SQLite
database and a local ACP executable.

The agent accepts explicit service bindings for Harness, GitHub Connect, and
Chat replies. A live run needs a named provider connection, a scoped credential
lease, a disposable repository, and a host-published branch whose tip matches
the checked commit. The live Chat ingress needs a connection with the same
room policy. The offline path uses fixture transports for both providers.

Read the final Harness event by cursor before pruning its journal. The
Flow checks committed bytes and changed paths independently. It saves
the candidate after both checks pass. Scripted inference proposes a
title for that exact commit. Ash stores the title and model request
with the checked commit. Recovery uses the saved proposal. A retry
after failure before creation sends the same provider request again.

```sh
mix test lib/jido_lab/journeys/software_delivery/cases/lost_publication_reply
```
