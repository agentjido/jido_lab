# Review a Sanity content release with source evidence

A Jido agent queries the current Sanity draft and reads the release source with
the read-only Notion Connect action. The agent prepares a draft edit with a
citation and submits it and a proposed schema change to an independent reviewer.
The scripted reviewer checks the export limit against the source and declines
removal of a required production field.

## Expected result

The editor approves the draft and declines the schema change. The Sanity
mutation includes the reviewed draft ID, its revision, the exact reviewed
text, and the Notion citation. One draft update succeeds. Repeating the
decision does not create another update. The published article, Notion page,
and schema stay unchanged.

The tests also check an unsupported claim and a concurrent edit that causes a
revision conflict. The default run uses a scripted inference client, a Notion
client fixture, and an in-process Sanity HTTP fixture. It runs with synthetic
credentials.

## Run it

Run the steps or the tests from the [Lab workbench](/workbench/sanity-copilot-eve-template).
For CLI verification, run:

```sh
mix test lib/jido_lab/scenarios/content_publishing/examples/sanity_copilot_eve_template
```

[Sanity Query API](https://www.sanity.io/docs/http-reference/query)
and [Sanity Mutation API](https://www.sanity.io/docs/http-reference/mutation).
[Eve plan](https://github.com/vercel/eve/tree/main/apps/templates/sanity-copilot-eve-template).
