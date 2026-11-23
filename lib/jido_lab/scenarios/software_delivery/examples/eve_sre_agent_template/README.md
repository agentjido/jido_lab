# Investigate a seeded service incident

A latency alert starts a Jido investigation. The agent reads metrics,
deployments, and events through a file Realm with a read grant. It compares
two changes and groups the events by cause.

## Expected result

The report cites the pool configuration change and the first latency
breach. It rejects the earlier banner deployment because latency stayed
below the limit after that change. The log summary cites the earliest
event for each cause. The Realm operation log shows three reads and zero
writes. An alert without a breach returns no diagnosis.

## Run and verify

Open `/workbench/eve-sre-agent-template`. The inputs and the model review
are local fixtures.

```sh
mix test lib/jido_lab/scenarios/software_delivery/examples/eve_sre_agent_template
```
