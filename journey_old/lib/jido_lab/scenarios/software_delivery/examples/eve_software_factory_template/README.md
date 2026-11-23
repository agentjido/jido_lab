# Recover an issue-to-draft-PR workflow

The factory receives one GitHub documentation issue twice and stores
one Ash job. Its UI requires approval before a Harness worker can use
the disposable Realm checkout.

## Expected result

A rejected plan starts no coding run. The first approved candidate
weakens the fixture test. It passes its own test, but an independent
checkout rejects it and no draft pull request opens. The second worker
saves a patch and stops. A replacement reviews the exact commit from
the saved state and confirms that the seeded acceptance check passes.

One fixture draft pull request names the approved plan, reviewed commit,
and tested commit. One Slack receipt cites it. Replay adds no pull
request, post, or merge. The sibling repository stays clean. The run
reports elapsed time, review rounds, and scripted model cost.

## Run and verify

Open `/workbench/eve-software-factory-template` and select **Run example**.
The example uses local Git, a scripted ACP provider, fixture GitHub and
Slack clients, and a scripted evidence review.

```sh
mix test lib/jido_lab/scenarios/software_delivery/examples/eve_software_factory_template
```
