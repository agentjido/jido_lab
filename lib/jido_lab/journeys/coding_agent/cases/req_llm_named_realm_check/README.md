# Run a named check in Realm

Send the coding agent a signal to run the host-approved `regression` command.
Realm stages the ReqLLM source and candidate test in Docker. The command runs
a fixed copy of the acceptance suite supplied by the host.

The suite fails on the baseline and fails again when the candidate weakens
its test. It passes after the source fix. Record the run ID, source reference,
and input revision. A host edit then changes the source. Realm rejects the old
reference and returns a new reference when the check runs on the current files.

The case needs a running Docker daemon and a local `elixir:1.19-alpine` image.
Set `JIDO_LAB_REALM_CHECK_IMAGE` to use another local image with Elixir and
`/bin/sh`. The check runs with the container network disabled.

Run the Workbench **Test** tab or run its Docker test directly.

```sh
mix test lib/jido_lab/journeys/coding_agent/cases/req_llm_named_realm_check --only stress
```
