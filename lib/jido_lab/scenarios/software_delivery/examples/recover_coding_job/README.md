# Recover a paused coding job

A host starts a Harness task in a Local Realm. The task writes a README
change and returns a patch. Ash stores the approved input digest and the
staged artifact reference. The fixture stops the first host after staging.

## Expected result

The replacement host reopens the same Realm, reads the proposed patch,
and approves the stored artifact only if its bytes and the approved input
still match the Ash record. The next acceptance attempt makes no change.
A changed approved input leaves the artifact staged.

## Run and verify

Open `/workbench/recover-coding-job` to see the acceptance and a scripted
model review. The fixture uses Elixir, a temporary Realm, and Ash ETS
within one BEAM instance.

```sh
mix test lib/jido_lab/scenarios/software_delivery/examples/recover_coding_job
```
