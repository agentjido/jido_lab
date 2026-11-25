# Transfer an incident while specialists are working

Start a versioned Loom incident procedure and ask two Jido specialists to
read dependency records through Connect. Hold one report in transit while
the coordinator transfers the incident from the day shift to the night
shift. Stop the original specialist, then deliver its delayed report.

Each specialist sends the fetched record to scripted inference. The delayed
report keeps its original revision and model request ID in Ash. The new
reports have different request IDs and form the Realm evidence bundle for
revision 2. Only the new owner can approve its
digest. A successful approval creates one fixture remediation work item.
The fixture retains one Chat handover receipt and one remediation request
after replay.

A live check can supply a scoped Connect connection and a dedicated Chat
room. Bind the UI actor to the current owner and use a test queue for the
remediation request.

```sh
mix test lib/jido_lab/journeys/incident_response/cases/transfer_active_incident
```
