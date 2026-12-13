# Resume a playbook from UI approval

Save the run and its approval wait through the AshJido store. Open its
Jidoka UI action, stop the agent, and reopen SQLite. Submit the original
typed action. The stored run closes the same wait and releases the
cycle-count procedure.

The run and wait IDs stay the same. The stored history contains one
release step after approval and after replay.

The case uses a local SQLite file and has no external service fixture.
A deployed host needs persistent Ash storage and a UI host authorized
to supply the action for the correct run.

```sh
mix test lib/jido_lab/journeys/work_systems/cases/resume_playbook_approval
```
