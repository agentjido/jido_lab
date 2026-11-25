# Lab scenario instructions

Use the [integration journey map](../../../docs/integration-journey-map.md)
to find the use case and SDK contract. Add a scenario when it proves a
contract or a failure case that the current scenarios do not cover.
Use the [best practices](../../../docs/jido-implementation-practices.md#best-practices)
to review the case.

Put each scenario directly under `lib/jido_lab/journeys/<journey>/cases/`.
Use lowercase folder names with underscores. Assign each stable scenario ID
to one use case in the [journey index](../journeys.exs). If a scenario shows
agent topology or managed room lifecycle, keep its worker definitions in the
journey and show where the primary agent interacts with them.

Each runnable folder contains:

- `scenario.ex` with one entry module that uses `Jido.Lab.Scenario`. Put the
  stable ID and short summary in `definition:` or `definition/0`.
  Set `inference: :lab_settings` when the run follows the header toggle, or
  `inference: :fixture` when it always uses scripted model responses. Omit
  `inference` for runs that use no model. The Workbench shows this at Run.
- `README.md` with the scenario title in the first heading. Describe the
  integration, input, expected evidence, prerequisites, and test command.
- A Workbench Source link to the journey agent. Set `primary_agent` with its
  `:module` and source `:file`. Use `sources:` to include `agent.ex` and
  related files. Give the previews unique names within the scenario.
- `scenario_test.exs` with at least one check that runs the default fixture
  and verifies the outcome in the guide. Keep sample data and expectations
  with the scenario. Use the journey folder for fixtures that several of its
  scenarios share.

## Signal steps and evidence

1. Use `setup/1` to start a fresh agent through `Jido.Lab.Runtime`, prepare
   isolated fixtures, and record the starting state when needed. Put the
   running agent under `:agent` in the step state. Use `close/1` to release
   resources when the run ends.
2. Use [`%Step{}`](../scenario/step.ex) in `steps/0` for calls to the
   agent runtime. Each step has a label, an inbound signal, and an
   `observe` callback. Use the package's signal constructor when it
   supplies one. Build the signal from run state when it needs data from
   an earlier step. For a package ingress such as Chat, use a step that
   calls that ingress and records the delivered signal and observed effect.
3. Use multiple steps when one observed result supplies the next signal's
   input. The [concurrent edit case](coding_agent/cases/req_llm_preserve_concurrent_edit/scenario.ex)
   carries the observed revision from read to write. Use one step when
   there is one inbound request. Tool calls inside that request are part
   of the agent turn.
4. In `observe`, check the public reply or measure the actual effect through
   an independent read. Use the file revision, stored record, captured
   delivery, or other evidence that proves the outcome. Use
   `observe_error` when the signal must fail, and verify the error and the
   resulting state. Record the signal type and the observed result in Evidence.

Use the same signal boundary in the Workbench and the default fixture test.
For an agent-owned Chat connection, declare it with `chat do` and admit
messages through `Jido.Chat.Plugin.ingest/3`. Use `Agent.cmd/3` and direct
Action calls in focused tests where those calls are the subject of the test.

Use scripted inference when the scenario needs a model response or tool
request. Run the real Jido integration and use its behavior to decide pass
or fail. For tool calls, check dispatch, the observed effect or rejection,
and the result returned to the correct turn when those behaviors are part
of the contract. Check reply fields and values that the public contract
specifies.

Tag the repeatable workbench tests with `:lab_verification`. Give slower or
live-provider checks their own `:stress` or `:live` tag and leave them out of
`:lab_verification`. ExUnit owns the verification verdict.

From the Lab root:

```sh
mix test lib/jido_lab/journeys/<journey>/cases/<scenario>
mix test lib/jido_lab/journeys/<journey>/cases/<scenario> --only lab_verification
```

## SDK integration checks

- Use a Jido Flow for steps that share an observation or depend on each
  other. Pass the observed value and its revision to the next step.
  Use the Jido execution boundary for Actions where the resources support
  task execution. Keep local database work in the process that owns its
  repository and transaction. Use a Flow map for repeated Actions and a
  parallel component for independent checks on the same saved input. Use a
  choice when the result of one check selects an external effect.
- Get verified actor and service identities from runtime context. Keep
  deployment identity in the agent definition. Use route defaults for
  values that callers can override. Use the SDK signal schema at each package
  ingress. Use the normalized Chat item ID for admission. Keep the provider
  room and message IDs for replies. Check supported content in the route.
- Bind a durable request to its target, content, revision, and approval
  where they control its effects. Accept an exact replay. Reject a conflicting
  replay before the affected integration runs. Check the saved connector
  destination and Realm workspace identity before recovery performs I/O.
- Save intent before an external write that can lose its reply. Read the
  external state before you retry the write. Save the provider receipt ID
  in the business record and the Signal ID in trace evidence.
- Resolve the runtime target before committing an approval. Commit related
  database changes together when they share a repository. Keep the saved wait
  and worker run identifiers with their respective results. Create the wait
  and the domain record in the same transaction when they share a store.
  Confirm provider effects before the transaction that saves the receipt.
  When a review authorizes a prepared connector action, save the portable
  plan with the draft and include its ID in the approval.
- Bind completions to the original worker, session, or revision. Check its
  status before recording the effect. Replay a Harness terminal event from
  its output cursor before pruning the journal. After a rejected maintenance operation,
  verify that the saved definition can still serve its address.
- Declare managed agents and their report destinations in the topology.
  Observe delivery at the receiving agent's store. For a waiting Flow,
  verify that its matching signal, cancellation, or timer settles the
  original turn.
- Follow connector page metadata before declaring a record absent. Limit the
  search to a finite request budget and report an incomplete search
  as such. Use a provider read to confirm the exact target of a write.
  Carry the prior revision into an explicit checkpoint save.
- Verify the active branch, base commit, and permitted paths around worker file changes.
  Re-read the proposed bytes after a Harness review turn.
  Restore a rejected path only while its intended checkout identity matches.
- Use the package's normalized SDK result shape in fixtures. Check stored
  data, provider calls, and resource cleanup in addition to the agent reply.
  Match expected failures by type or reason and check the refused effect.
  Keep the default client in the path when testing provider request encoding.
  Keep the agent trace if a later observation fails. Match events to the
  submitted signal span. Show a lost call reply as unknown and keep the
  submitted turn ID for recovery. Add selected tool arguments to the span
  before execution so exception evidence keeps them.
- Bind a Memory read grant to the Flow that uses it. Keep record fields
  outside the grant out of the reply. Verify the current access policy
  before recall and again before delivery.
- For Jido AI Thread checks, match tool call and result IDs through the
  public projection. Check that a failed request stays out of later
  context. When the caller owns the Session, keep the returned Thread
  entries with that caller and verify the agent Session is unchanged.

The [catalog test](../../../test/jido_lab/catalog_test.exs) runs the default
offline Workbench inputs. Use focused tests for failure variants and stress.

## Planned scenarios

Use the same folder, README, and journey index. In `scenario.ex`, use
`Jido.Lab.Scenario, status: :planned` with a stable ID and summary.
Record **Input**, **Steps**, and **Expected evidence** in the README. Use
`follow_up_to` for a parent ID and `source_url` for a source template.
Add runtime callbacks and ExUnit tests when you implement the scenario.
Keep the folder and ID and remove the `:planned` status.

## Source previews

Register source-only examples in [the reference manifest](../../../priv/references/index.json).
The Source Archives journey displays these entries without runnable code.
