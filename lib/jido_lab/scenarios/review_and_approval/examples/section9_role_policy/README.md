# Check a Section 9 evaluator proposal

Compare a permitted evaluation with an attempt to submit the evaluator’s own repair.

Section 9 checks the proposed action and replacement state before it writes to its
ledger. The evaluator can evaluate a candidate. The implementer owns candidate
submission. This example exercises that same check with a scripted proposal.

## Expected result

The default run permits the evaluator to evaluate a candidate.

## Run and verify

Open this example in the Lab workbench at `/workbench/section9-role-policy`. Use the default inputs to run the example. Select **Verify example** to run its ExUnit checks. From the Lab root, use:

```sh
mix test lib/jido_lab/scenarios/review_and_approval/examples/section9_role_policy
```
