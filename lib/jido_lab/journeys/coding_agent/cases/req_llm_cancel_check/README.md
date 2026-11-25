# Cancel a check and reject its late result

The Coding Agent starts a host-approved command in the Shell attached to a
memory Realm. The scenario sends `coding.check.lifecycle` to start and
cancel the same check. The observer identifies the running worker and checks
that an early result leaves it running with no report. After cancellation,
Shell clears the command and the worker exits.

The fixture then delivers a passing result for the cancelled ID. The agent
ignores it. Read the agent snapshot and the Realm to verify that the check
stays cancelled and the pass report is absent.

The agent then starts a fresh check in the same Shell. The observer receives
its output and completion and finds a report for the new check ID.

The scripted inference test reads the source through the agent and returns
its revision in a structured response. The Shell check uses the model
request ID and that revision. A delayed result for the cancelled request
cannot complete the replacement, even when its ID is changed to match.
Only the result for the replacement ID and revision creates a report.

This case uses the local Shell backend. The fixture submits the late result
directly, so it can control when the result arrives. For a manual run, cancel
within a minute of starting the bounded worker.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_cancel_check
```
