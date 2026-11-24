# Recover a Chat attachment import

Admit a Telegram file delivery through the journey agent. Save its resource
reference in Ash, download the attachment through Chat, and write its verified
bytes to Realm. Stop before completion. Reopen the same SQLite and Realm
paths, then replay the original delivery and verify the saved file.

There is one completed import, one Realm file, and one provider download.
The original digest matches the file and the completed Ash record after
replay.

The fixture supplies Telegram file bytes. Live setup needs a Telegram
attachment client, durable case storage, and an isolated Realm for the
authorized conversation.

```sh
mix test lib/jido_lab/journeys/document_work/cases/recover_attachment
```
