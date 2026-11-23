# Recover and monitor a pending batch job

A Jido agent owns the queue, retry counts, alert records, and completion
receipts. It uses Jido's file persistence store to keep this state through
instance restarts.

1. Queue `batch-27`. The first worker call fails. Checkpoint the pending job
   and one alert record.
2. Stop the Jido instance. Start a new instance with the same namespace and
   store. Activate the same agent address and check the restored state.
3. The second worker call fails. The third completes the job and records one
   receipt. Send a new attempt signal for the same job ID. Check the worker
   call count stays at three.
4. Replace the instance again. Check the empty queue, one alert, and one
   completion receipt.

## Expected result

The same job survives the first restart. It completes on attempt three
with one alert and one receipt. The replay leaves the queue empty.

The fixture simulates worker responses. It records alerts in the agent state.
A scripted model reviews the evidence. All runs use a temporary directory
and restart a Jido instance within one BEAM VM.

From the Lab root:

```sh
mix run -e 'IO.inspect(Jido.Lab.V3JobRecovery.exercise())'
mix test lib/jido_lab/scenarios/agent_operations/examples/v3_job_recovery
```
