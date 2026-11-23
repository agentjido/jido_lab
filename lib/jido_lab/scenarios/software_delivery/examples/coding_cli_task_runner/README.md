# Coding CLI task runner

A Jido agent starts two detached Harness runs with an OpenCode ACP profile.

## Expected result
The first run writes a README in a temporary worktree. The second sends a
progress message and waits. The host cancels the run and checks that the
fixture process stops and that its README has the original content.

A third run gets a host-owned Local Realm directory as its checkout.
It returns a patch. ExUnit compares that patch with the file read back
through Realm and checks that the sibling checkout keeps its checksum.

## Run and verify

Select **Run example** to see the result and the scripted model review.
Select **Verify example** to check the file, event replay, and cancellation
with ExUnit. The default fixture uses Elixir on the host and a simulated
ACP provider. It does not require OpenCode, a model key, or a remote service.

```sh
mix test lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner
```
