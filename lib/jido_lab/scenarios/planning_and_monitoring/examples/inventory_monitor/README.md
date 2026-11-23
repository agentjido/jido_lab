# Inventory monitor

An inventory agent compares versioned stock snapshots. It sends a Jido
Signal when a product that had at least ten units drops below ten units.

## Expected result

The receiver gets two alerts for paper, at revisions 2 and 5. The alert
at revision 5 follows a recovery to ten units. The initial snapshot,
continued low stock, duplicate revision, and older revision give no alert.

## Run and verify

Open `/workbench/inventory-monitor` and select **Run example**. A scripted
model reviews the received signals. The fixture uses no external services.

```sh
mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/inventory_monitor
```
