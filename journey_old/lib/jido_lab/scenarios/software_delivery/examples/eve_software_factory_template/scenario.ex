defmodule Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../factory.ex",
      "../../factory_job.ex",
      "../../checkout.ex",
      "../../factory_review.ex",
      "../../coding_run.ex",
      "../../harness/acp_fixture.ex",
      "../../harness/fixture_acp.exs",
      {"repository_fixture.ex", "../eve_coding_agent_template/fixture.ex"}
    ]

  alias Jido.Lab.Journeys.SoftwareDelivery.Agent

  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.{Checkout, Fixture, Job, Review}

  @weak "weaken documentation test"
  @fix "patch"

  @impl true
  def definition do
    %{
      id: "eve-software-factory-template",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.factory.command")},
      summary: "Recover a reviewed documentation patch into one draft PR and Slack receipt.",
      packages:
        ~w(jido ash_jido jido_chat jido_connect jido_connect_github jido_harness jido_realm jidoka_ui),
      fixture:
        "Ash job record, fixture GitHub and Slack applications, two ACP candidates, and scripted review",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-software-factory-template"
    }
  end

  @impl true
  def steps, do: [{"Reject a plan and recover an approved job", &prove/1}]

  def exercise(decision) when decision in ["approve", "reject"] do
    Fixture.observe(fn id, root, executable ->
      checkout = Path.join(root, "assigned")
      sibling = Path.join(root, "sibling")
      started = System.monotonic_time(:millisecond)

      try do
        with {:ok, base} <- Checkout.prepare(checkout),
             {:ok, _} <- Checkout.prepare(sibling),
             {:ok, before} <- Checkout.status(sibling),
             {:ok, initial} <- prepare(id, base, decision),
             {:ok, outcome} <- run(initial, root, executable),
             {:ok, ^before} <- Checkout.status(sibling),
             {:ok, final} <- Ash.get(Job, id) do
          {:ok,
           Map.merge(outcome, %{
             job:
               Map.take(final, [
                 :id,
                 :issue_id,
                 :base,
                 :status,
                 :candidate,
                 :reviewed,
                 :test_commit,
                 :draft_pr,
                 :rounds
               ]),
             elapsed_ms: System.monotonic_time(:millisecond) - started,
             model_cost: 0
           })}
        end
      after
        case Ash.get(Job, id, not_found_error?: false) do
          {:ok, %Job{} = job} -> Ash.destroy(job)
          _ -> :ok
        end
      end
    end)
  end

  defp prepare(id, base, decision) do
    Agent.with_fixture(
      fn agent ->
        issue = Agent.command_signal!(%{operation: :triage, base: base})

        with {:ok, %{id: ^id, issue_id: 99, duplicate: false}} <- call(agent, issue),
             {:ok, %{id: ^id, issue_id: 99, duplicate: true}} <- call(agent, issue),
             {:ok, job} <- Ash.get(Job, id),
             snapshot = Jido.AgentServer.snapshot(agent),
             {:ok, surface} <- Review.plan(job, snapshot.agent_address),
             {:ok, _owner, signal} <- Review.decision(surface, decision),
             {:ok, %{status: status}} <- call(agent, signal) do
          {:ok, %{id: id, status: status}}
        end
      end,
      state: %{job_id: id}
    )
  end

  defp run(%{id: id, status: :plan_rejected}, root, executable) do
    context = %{worktree: root, executable: executable}

    case worker(id, %{operation: :stage, prompt: @weak}, context) do
      {:error, %{details: %{reason: :plan_required}}} -> {:ok, %{rejected: true}}
      other -> {:error, {:unexpected_rejected_plan, other}}
    end
  end

  defp run(%{id: id, status: :approved}, root, executable) do
    context = %{worktree: root, executable: executable}

    with {:ok, %{candidate: weak}} <-
           worker(id, %{operation: :stage, prompt: @weak}, context),
         {:ok, %{candidate: ^weak, accepted: false, tests: tests}} <-
           worker(id, %{operation: :review}, context),
         {:error, %{details: %{reason: :review_required}}} <-
           worker(id, %{operation: :publish}, context),
         %{pr: [], posts: []} <- Fixture.effects(id),
         {:ok, %{candidate: strong, activation: producer}} <-
           worker(id, %{operation: :stage, prompt: @fix}, context),
         {:ok, %{candidate: ^strong, accepted: true, tests: ^tests, activation: reviewer}} <-
           worker(id, %{operation: :review}, context),
         true <- producer != reviewer,
         {:ok, %{number: number, replay: false}} <- worker(id, %{operation: :publish}, context),
         {:ok, %{number: ^number, replay: true}} <- worker(id, %{operation: :publish}, context) do
      {:ok,
       %{
         rejected: false,
         weak_commit: weak,
         producer: producer,
         reviewer: reviewer,
         test_output: tests
       }}
    else
      other -> {:error, {:unexpected_factory_flow, other}}
    end
  end

  defp worker(id, data, context) do
    Agent.with_fixture(
      fn agent ->
        activation = Jido.AgentServer.snapshot(agent).agent_activation_id

        with {:ok, result} <- call(agent, Agent.command_signal!(data), context),
             do: {:ok, Map.put(result, :activation, activation)}
      end,
      state: %{job_id: id}
    )
  end

  defp call(agent, signal, context \\ %{}) do
    case Jido.AgentServer.call(agent, signal, context: context) do
      {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
      {:ok, %{status: :failed, error: reason}} -> {:error, reason}
      {:error, _} = error -> error
    end
  end

  defp prove(state) do
    with {:ok, rejected} <- exercise("reject"),
         {:ok, accepted} <- exercise("approve"),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the approval gate, review rounds, exact tested commit, and draft PR count.",
             %{rejected: rejected, accepted: accepted},
             "The rejected plan ran nothing. Two reviews led to one draft PR for the tested commit."
           ) do
      {:ok, state,
       [
         {"Rejected plan coding runs", Integer.to_string(length(rejected.runs))},
         {"Review rounds", Integer.to_string(accepted.job.rounds)},
         {"Published commit", accepted.job.reviewed},
         {"Fixture test", accepted.test_output},
         {"Draft PR", Integer.to_string(accepted.job.draft_pr)},
         {"Elapsed milliseconds", Integer.to_string(accepted.elapsed_ms)},
         {"Scripted model cost", Integer.to_string(accepted.model_cost)},
         {"Scripted model review", review}
       ]}
    end
  end
end
