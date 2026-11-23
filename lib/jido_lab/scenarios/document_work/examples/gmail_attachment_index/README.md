# Gmail attachment index

Give a Jido agent two fixture pages of Gmail attachment references.
The agent downloads each supported text attachment through Connect.
It saves the file and records the message ID, attachment ID, and digest
in a Local Realm manifest.

## Expected result

The second page includes a repeated reference. Replaying both pages keeps
the same two files and two manifest rows. An unsupported image produces
no file. A changed file at a recorded path causes an import error.

## Run and verify

Open `/workbench/gmail-attachment-index`. The fixture supplies the
attachment IDs to the agent. The Gmail client and model review run
locally.

```sh
mix test lib/jido_lab/scenarios/document_work/examples/gmail_attachment_index
```
