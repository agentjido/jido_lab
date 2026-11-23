# Map routing

A standalone Jido agent finds routes on a fixed directed road graph.
Each road has a travel time in minutes. The agent searches for the route
with the least travel time and skips roads that are closed.

## Expected result

The route from Depot to Clinic takes 7 minutes through River and Market.
After the Market-to-Clinic road closes, the shortest route goes through
Hill and takes 11 minutes. A separate grader adds the time for each road
and compares the sum with the reference. It rejects longer routes,
closed roads, and missing roads. A disconnected destination returns no route.

## Run and verify

Open `/workbench/map-routing`, select **Start run**, and run both steps.
A scripted model reviews the selected roads and their verified travel time.
The road graph and travel times are local fixtures.

```sh
mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/map_routing
```
