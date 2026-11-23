# Review policy evidence

The Jido agent reads a synthetic policy pack from its file Realm. It
answers questions by topic and cites the matching section. It also
checks a draft, a vendor questionnaire, and three support replies. It reads
a separate synthetic public-data table from the same Realm.

## Expected result

Two policy questions return their exact answers and sections. An
unknown topic returns a reason. The draft audit flags one claim with
the wrong retention period and one with a missing section. The vendor
questionnaire flags both unsupported answers and keeps the supported
one. The support reply grader accepts one reply and rejects a correct
statement with the wrong citation or with no citation. The public-data
check cites each matching row, gives the source value for a contradicted
claim, and cites no row when the place, year, and metric do not match.
A scripted model reviews the results.

## Run and verify

Open `/workbench/policy-evidence` or run:

```sh
mix test lib/jido_lab/scenarios/review_and_approval/examples/policy_evidence
```
