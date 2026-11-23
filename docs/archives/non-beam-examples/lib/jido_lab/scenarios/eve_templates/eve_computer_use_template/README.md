# Take over the browser in Street View Expedition

## Input

An offline panorama, a map, fixed true coordinates, and a ten-action browser budget.

## Steps

1. Start the round and watch the agent take its first browser action.
2. Take control, turn the camera to a different view, and return control.
3. Resume the agent. Record its next screenshot, action count, and final map pin.

## Expected evidence

The tool log shows zero agent actions during takeover. The next observation reflects the changed view. The grader records one guess and its distance error.
