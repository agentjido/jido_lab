# Independent patch acceptance

A scripted Harness provider produces two candidates for a report formatter.
One changes the candidate test to accept any nonempty string. The other
corrects the formatter and keeps the original assertion. Each candidate
gets a commit in a temporary Git repository inside a Local Realm.

## Expected result

Both candidates pass their own tests. A fixed suite runs each committed
formatter in a separate checkout. It rejects the weakened assertion and
accepts the implementation fix. An agent records each verdict in Ash with
its exact commit. The workbench shows both records using Jidoka UI.

## Run and verify

Open `/workbench/independent-patch-acceptance`. The fixture needs Git and
Elixir. It uses its own local source files and a scripted model review.

```sh
mix test lib/jido_lab/scenarios/software_delivery/examples/independent_patch_acceptance
```
