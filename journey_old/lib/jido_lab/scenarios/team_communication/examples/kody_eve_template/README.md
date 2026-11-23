# Send a weekly maintainer digest

A Jido agent uses Jido Timer to calculate the weekly due time. The
fixture clock reaches Monday at 09:00 UTC. The agent reads open
issues and sends their titles and links to a fixture mailbox.
Replaying the clock event leaves one email.

GitHub Connect verifies and normalizes signed issue-comment deliveries.
One maintainer asks for the open issues and gets a reply on the same
issue. An administrator on a different repository asks the same question.
A third account's role lookup fails. The Connect host policy denies both
accounts before the issue-list action reaches the GitHub client.

## Expected result

The digest and the reply cite open issues #41 and #43. Issue #42 is
closed. Replay adds zero emails and zero comments. Both denied accounts
cause zero issue reads and zero writes. All webhook comments have the
same author association. The host policy checks the current role for
the target repository.

This run uses a test clock, fixture role lookup, local GitHub client,
fixture mailbox, and scripted evidence reviewer.

## Run and verify

Open `/workbench/kody-eve-template`. Select **Run scenario**. Open **Test**
and select **Run tests** to run the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/team_communication/examples/kody_eve_template
```

See the [Kody Eve template](https://github.com/vercel/eve/tree/main/apps/templates/kody-eve-template)
for the source flow.
