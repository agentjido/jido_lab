# Publish the reviewed CMS revision

A Jido agent prepares a Contentful publication for revision 7. The
fixture changes the draft to revision 8 while the editor's original
Slack approval is pending. That approval makes zero requests. A
writer without publication rights also tries the current Slack button.
The agent checks the actor from the normalized Slack event and rejects
the approval.

The assigned editor approves revision 8. A test clock delivers an
early tick followed by the due tick at 13:00 UTC. The agent commits
the prepared Connect action at the due time. The HTTP request carries
the exact reviewed revision in `X-Contentful-Version`.

## Expected result

The fixture records one publication of revision 8 by the assigned
editor. Replaying the due tick makes zero additional requests. ExUnit
also changes the draft after a valid approval but before the due tick.
The original version reaches the provider, gets a conflict, and
creates zero publications.

The scenario uses Slack event fixtures, a Lab-specific Connect
integration, an in-process Contentful HTTP fixture, and scripted
evidence review. It requires no service credentials.

## Run and verify

Open `/workbench/eve-contentful-agent-template`. Select **Run scenario**.
Open **Test** and select **Run tests** to run the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/content_publishing/examples/eve_contentful_agent_template
```

See the [Eve Contentful Agent template](https://github.com/vercel/eve/tree/main/apps/templates/eve-contentful-agent-template)
and the [Contentful publication API](https://www.contentful.com/developers/docs/references/content-management-api/entries/publish-an-entry/).
