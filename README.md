# Jido Lab

Jido Lab is an internal Phoenix LiveView app for small, runnable Jido
examples. Use it to document workflows, inspect integrations, and reproduce
edge cases with controlled inputs.

## Start the lab

From the Jido workspace root, with Elixir 1.19 or later and Erlang/OTP 27 or
later:

```sh
cd jido_lab
mix setup
mix phx.server
```

`mix setup` installs the Mix dependencies. The default examples use
Elixir fixtures and run without service credentials. Harness and
repository examples use Git when they check commits or worktrees.
The [backlog plan](docs/plans/finish-example-backlog-goal.md) lists the
requirements for new examples.

Open [Jido Lab](http://127.0.0.1:4000). To use a different port, start with
`PORT=4016 mix phx.server` and open port 4016 in the browser.

The app binds to loopback. Core, Chat, Realm, Connect, Memory, and Praxis
use workspace checkouts. Use the V3-compatible Chat and Memory checkouts
with Core V3. Use the Connect V3 umbrella for
core and its providers. AshJido uses a pinned V3 Git revision.
Praxis needs SSH access to the private Tune dependency recorded in the lockfile.
The Lab overrides the transitive Core pin and keeps JSV at 0.28, which
uses IDNA 8. The lockfile records the resolved versions of the remote
dependencies.

### Reproduce the upstream patch checks

Lab uses the Core and Connect checkouts in `.jido_lab/sdk/` when present.
Create these worktrees from the Lab root to use the verified revisions
without switching branches in the workspace.

```sh
git -C ../jido_core/jido fetch origin main
git -C ../jido_core/jido worktree add --detach "$PWD/.jido_lab/sdk/jido" fd8f4ea4d3f625f985a0d268bfec1bca95560c1f
git -C ../jido_connect/jido_connect fetch origin release/3.0
git -C ../jido_connect/jido_connect worktree add --detach "$PWD/.jido_lab/sdk/jido_connect" 09ae02d92832caa59bd03d85791380e395768af1
mix setup
mix test
```

The Shell revision is pinned in `mix.lock`. See the
[sharp-edge backlog](docs/plans/jido-sharp-edge-backlog.md) for the checks
and the upstream pull requests.

## Set the default model

Open **Settings** in the Lab. Choose **LM Studio** and enter the model ID
shown by the local server, or choose **Hosted via ReqLLM** and enter a
`provider:model` ID. Select **Save settings**, then **Test saved model** to
send one short request. Select **Live LLM** in the Lab header to use the
saved model for new runs that support live inference. Select **Offline**
to use their local fixtures. The Lab keeps the saved model when you switch
to **Offline**.

Put provider keys in `.env` beside `mix.exs`. See [the env example](.env.example)
for keys and optional model defaults. Restart Phoenix after editing `.env`.
Exported environment variables take precedence over `.env`. The saved model
takes precedence over the defaults in `.env` and persists across restarts.
The settings file contains the provider, model ID, and inference selection. Scenarios call
[`Jido.Lab.Inference.generate_text/2` or `stream_text/2`](lib/jido_lab/inference.ex)
with a prompt or chat messages and optional ReqLLM options. The Lab supplies
the active model and returns the ReqLLM response. An offline selection returns
`{:error, :offline}`.

```elixir
{:ok, response} = Jido.Lab.Inference.generate_text("Say hello", max_tokens: 60)
ReqLLM.Response.text(response)

{:ok, stream} = Jido.Lab.Inference.stream_text("Say hello")
Enum.each(ReqLLM.StreamResponse.tokens(stream), &IO.write/1)
```

## Journeys

See the [integration journey map](docs/integration-journey-map.md) for active
the 14 ranked fixture results, scenario guides, and deferred Studio work.

The Coding Agent journey starts with a [ReqLLM patch example](lib/jido_lab/journeys/coding_agent/cases/req_llm_verified_patch/README.md).
Run it to verify an edit made by the coding agent in a memory Realm.
See [next scenario ideas](docs/plans/next-scenario-wave.md) for proposed
Jido integration cases and their pass conditions.
See the [journey archive](journey_old/README.md) for the previous examples.

## Add a runnable scenario

Follow the [scenario instructions](lib/jido_lab/journeys/AGENTS.md).
Use [`$lab-proof`](.agents/skills/lab-proof/SKILL.md) when you need to prove
a new package integration.
Use [`$kata-lab-agent-design`](.agents/skills/kata-lab-agent-design/SKILL.md)
to design or refine the agents in runnable scenarios.

1. Add an unnumbered folder under
   `lib/jido_lab/journeys/<journey>/cases/<scenario>/`. Add a `README.md`,
   `scenario.ex`, the example inputs, and at least one `*_test.exs`.
   Put the shared agent and its business logic in the journey folder.
2. Use [`Jido.Lab.Scenario`](lib/jido_lab/scenario.ex) in the entry module.
   Give `definition/0` a stable ID and a summary. Add fields, packages, a
   fixture label, or a `Jido.Lab.Web` LiveView as needed.
3. Add the ID to one use case in the [journey index](lib/jido_lab/journeys.exs).
   Use `primary_agent` and `sources:` to link the journey agent in **Source**.
   The first README heading supplies the title. The body supplies the guide, which appears on the **Run**
   tab for guided scenarios.
4. Use `setup/1`, `steps/0`, and optional commands and cleanup for the guided
   run. The workbench finds source in the folder. Use `sources:` for extra
   shared files outside it. An [evidence block](lib/jido_lab/evidence.ex) can
   link to one of these files.
5. Assert the README's expected result in the default fixture test. Tag repeatable
   tests with `:lab_verification`. In the workbench, open **Test** and select
   **Run tests**. It runs those tests in a separate Mix process. The Lab
   checkout and Mix must be available to the web app.

```sh
mix test lib/jido_lab/journeys/<journey>/cases/<scenario>
mix test lib/jido_lab/journeys/<journey>/cases/<scenario> --only lab_verification
```

Use `mix test` for the full suite. Add `--include stress` or `--include live`
when you intend to run tests with those tags.

### Shared runtime and data

Use [`Jido.Lab.Runtime`](lib/jido_lab/runtime.ex) to start normal scenario
agents. Use [`Jido.Lab.Inference`](lib/jido_lab/inference.ex) for the active
model. Reuse the local Chat and Workspace helpers for compatible fixtures.
Keep Ash domains with their journeys and use ETS for repeatable local tests.

### Planned examples and source archives

For a planned example, use the same folder and index. Set
`use Jido.Lab.Scenario, status: :planned` in `scenario.ex`. Put the input,
steps, and expected evidence in the README. Set `follow_up_to` if it extends
a runnable scenario and `source_url` if it has a source template. Keep the ID
when you add the runtime callbacks and tests.

For an archived preview, add reviewed source under `priv/references/<id>/`
and register it in the [reference manifest](priv/references/index.json). Set
`successor` to the ID of the runnable or planned scenario.

The [runner](lib/jido_lab/run.ex) is independent of Phoenix. Run `mix test`
to check the journeys, source previews, and starter scenarios on demand.
