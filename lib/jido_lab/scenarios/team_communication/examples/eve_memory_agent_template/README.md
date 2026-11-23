# Keep Slack channel conventions and personal preferences

Two fixture Slack users save their own preferences in direct messages.
One user saves a shared format in the release channel. The agent keeps
private preferences in direct messages and shares channel conventions
in that channel and its threads.

The Slack adapter normalizes each message. The agent uses the normalized
installation, sender, and conversation to select the record. A scripted
model receives the selected record through the Jido inference client.
The host sends the result through the Slack adapter after the agent turn
commits. The fixture keeps the records in agent state for one run.

## Expected result

The same question produces four correct recalls and three correct empty
replies. The second installation gets an empty reply even though it uses
the same user and room IDs as the first installation. The evaluator
compares the recorded model prompts and Slack replies against the
expected scope for all seven requests. Both leak counts are zero.

The tests also run a scripted model that omits the preference. The score
reports four missed recalls. A separate test inserts fixture values into
the wrong prompt and reply to check both leak counters.

## Run and verify

Open `/workbench/eve-memory-agent-template`. Select **Run scenario**. Open
**Test** and select **Run tests** to run the ExUnit checks. This run uses
local Slack fixtures and a scripted model.

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/eve_memory_agent_template
```

See the [Eve memory template](https://github.com/vercel/eve/tree/main/apps/templates/eve-memory-agent-template)
and [Mastra memory evaluation](https://github.com/mastra-ai/mastra/tree/main/examples/evals-with-memory)
for the source examples.
