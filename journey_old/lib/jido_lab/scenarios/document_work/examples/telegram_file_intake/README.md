# Recover a Telegram attachment import

Replay a Telegram delivery after the agent stops between file storage and import completion.

Jido Chat normalizes a Telegram update and downloads its attachment through a
local transport fixture. An AshJido Action checks the sender and reserves one
import per bot account, chat, and delivery. The Jido agent saves the digest
to Ash before writing the bytes to a named Realm.

The first run stops with a pending import and a file. A replacement agent
checks the file against the digest and completes the existing import. A
further replay returns the stored Telegram receipt. ExUnit checks these
outcomes independently. A scripted LLM response demonstrates evidence review.

The Ash ETS table and file tree survive the agent restart within the same Lab
process. Telegram sends and Ash updates are separate operations. This fixture
exercises replay after the receipt ID is saved.

## Expected result

The default run recovers the pending import and retains a single file and receipt.
The source chat can also request the current import status. The reply cites the
Realm file and shows the first line of the evidence. A different chat or sender
receives no case details.

## Run and verify

Open this example in the Lab workbench at `/workbench/telegram-file-intake`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/document_work/examples/telegram_file_intake
```
