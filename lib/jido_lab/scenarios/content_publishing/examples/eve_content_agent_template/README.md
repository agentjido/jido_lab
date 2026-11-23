# Draft in the team's voice from approved sources

A Slack request starts a Jido agent. The agent reads an approved claim
from a fixture Notion page and gives it to a scripted model. The
release-note style uses one sentence of at most 12 words. It starts
with “Keep” and omits banned words. The agent checks the sentence and
the claim before it accepts a draft for review.

The fixture changes export link retention from 24 hours to 48 hours.
The old approval causes zero writes. The writer reviews the updated
draft. An approval for the old draft and an approval from another
writer both fail.

## Expected result

One current approval creates one Notion page. It contains “Keep
export links open for 48 hours.” and cites the approved source page
and its updated revision. Replaying approval creates zero extra
pages. A scripted draft containing a banned word fails the style check.

The default run uses fixture Slack events and the Notion internal-token
profile with a local client. The writer's ID comes from the normalized
Slack message. The model uses Jido's structured inference boundary.

## Run and verify

Open `/workbench/eve-content-agent-template`. Select **Run scenario**. Open
**Test** and select **Run tests** to run the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/content_publishing/examples/eve_content_agent_template
```

See the [Eve Content Agent template](https://github.com/vercel/eve/tree/main/apps/templates/eve-content-agent-template)
for the source flow.
