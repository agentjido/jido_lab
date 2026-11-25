# Recover a Chat attachment import

Admit a Telegram file delivery through the journey agent. Save its resource
reference in Ash, download the attachment through Chat, and write its verified
bytes to Realm. Stop before completion. Reopen the same SQLite and Realm
paths, then replay the original delivery and verify the saved file.

There is one completed import, one Realm file, and one provider download.
Scripted inference receives the attachment text only when the file digest
matches a completed Ash import. The case rejects incomplete imports and
changed bytes without calling the model. Replay returns the saved model
receipt for the original digest.

The fixture supplies Telegram file bytes. Live setup needs a Telegram
attachment client, durable case storage, and an isolated Realm for the
authorized conversation.

```sh
mix test lib/jido_lab/journeys/document_work/cases/recover_attachment
```
