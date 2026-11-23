# V3 pilot · Add Chat to an approval agent

Can an SDK user add chat approval to a working Jido agent by following the public guides? The first loop tests two things. The agent must start one job for an approved request. A second developer must be able to add Chat from the same starting point.

## Codex prepares the starting app

1. Create a standalone Mix app under `pilots/approval_chat/starter/` in Jido Lab. Give it its own `mix.exs`, lockfile, and ExUnit tests. Run it from its own directory so it exercises a consumer install.
2. Build one agent with an app-owned approval plugin. It accepts a request ID and supports submit, approve, and reject. Only the first approval of a pending request can start a job. Use a test process that records **every** job start, including repeats. Test the direct approval path before adding Chat.
3. Select the Core and Chat V3 candidates. Record their exact versions or Git revisions. Supply the Core guide *Write a Stateful Plugin* and the Chat guide *Agent connections and the shared Sensor* from those revisions. Prepare local Telegram update fixtures for the cases below. Give each developer a clean copy of the passing Core-only starter, the same inputs, and the task below. Keep the maintainer notes and the other developer's work outside that directory.

## Claude Code makes the first attempt

Give Claude Code this task in a fresh session:

> Add `jido_chat` to this app. Let a user send `approve <request ID>` in the fixture room. Use the Chat plugin alongside the app's approval plugin. The first approval of a pending request starts one job. A repeated approval starts zero additional jobs. A rejected request starts zero jobs. The direct approval path must still pass. Use the supplied candidate versions, local Telegram updates, and public guides. Record the first step where you need to guess, read package source, or add a workaround. Include the command or guide section, what you expected, and what happened. Return your app changes and test results. If you get stuck, return the smallest failing example.

## Codex checks the behavior

From a clean copy of Claude Code's result, run `mix deps.get` and `mix test`. Record the resolved dependencies. Verify that the fixture enters through the public Chat adapter and plugin on a running agent. Use the [Lab Telegram FAQ example](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_faq_bot/README.md) as a maintainer reference for local input and replay.

Use one live agent. Make job recording synchronous, or wait for all effects from each input to finish. Read the independent recorder before sending the next input. Use the same completion check for the final rejection.

| Input | Expected job starts |
| --- | --- |
| Submit A through the app | 0 |
| Send `approve A` in message 101 | 1 for A |
| Replay the identical update for message 101 | Still 1 for A |
| Send `approve A` in a new update with message ID 102 | Still 1 for A |
| Submit B and approve B in a new message | 1 each for A and B |
| Submit C, reject it through the app, then send `approve C` | 0 for C |

The new message for A tests the approval rule even if Chat filters the identical delivery. B catches a guard that suppresses every approval after the first. This pilot covers sequential delivery during one agent lifetime.

## Fix one problem and repeat

1. **Codex reproduces the first obstacle.** Check Claude Code's report against the pinned guides and package revisions. Search the [Lab sharp-edge backlog](jido-sharp-edge-backlog.md) for the same symptom. Record a confirmed finding with its owner and smallest reproduction. A passing behavior test can still expose a missing guide step.
2. **Codex prepares the smallest correction.** For a guide problem, give the next trial corrected guide text. For a package defect, identify the owning package and rerun against its corrected candidate when available. Record any change to the candidate. If the first trial was clear, repeat with the original guides.
3. **A fresh Codex session repeats Claude Code's task.** Start from the saved Core-only app. Supply the same task and fixture inputs, plus the correction under test. Keep Claude Code's patch, transcript, and Codex's diagnosis with the maintainer. Run the same install and behavior checks on the second implementation.

Save the passing Chat change and its ExUnit tests as a patch against the starter under `pilots/approval_chat/`. Keep a short run record there with the versions used in each trial, install results, job counts, first obstacle, correction, and second attempt. Close the loop when the clean consumer install succeeds, both approval paths pass, and the fresh developer completes the task using the supplied guides. If a local path or dependency override is needed, record the exact reason and keep the normal consumer install open.
