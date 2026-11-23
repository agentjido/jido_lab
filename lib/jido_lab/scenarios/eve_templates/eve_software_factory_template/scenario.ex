defmodule Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate do
  use Jido.Lab.Scenario,
    sources: [
      "../../harness/shared/acp_fixture.ex",
      "../../harness/shared/fixture_acp.exs",
      {"coding_run.ex", "../../harness/coding_cli_task_runner/scenario.ex"},
      {"repository_fixture.ex", "../eve_coding_agent_template/fixture.ex"}
    ]

  alias Jido.{Chat, Connect}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.{Checkout, Fixture, Job, Review}

  @weak "weaken documentation test"
  @fix "patch"

  defmodule Agent do
    use Jido.Agent, name: "lab_documentation_factory"

    state do
      schema(Jido.Joi.object(%{job_id: Jido.Joi.string()}))
    end

    routes do
      signal_source("/lab/documentation-factory")

      route "lab.factory.command", as: :command do
        action input,
          schema:
            Jido.Joi.discriminated_union(:operation, [
              Jido.Joi.object(%{operation: Jido.Joi.literal(:triage), base: Jido.Joi.string()}),
              Jido.Joi.object(%{
                operation: Jido.Joi.literal(:stage),
                prompt: Jido.Joi.string()
              }),
              Jido.Joi.object(%{operation: Jido.Joi.literal(:review)}),
              Jido.Joi.object(%{operation: Jido.Joi.literal(:publish)})
            ]),
          context: context do
          Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.command(
            context.agent_state.job_id,
            input,
            context
          )
        end

        state(:unchanged)
        reply("lab.factory.result", from: output())
      end

      route "lab.factory.decision" do
        action %{"input" => decision},
          schema:
            Jido.Joi.object(%{
              "input" =>
                Jido.Joi.object(%{
                  "id" => Jido.Joi.string(),
                  "base" => Jido.Joi.string(),
                  "decision" => Jido.Joi.enum(["approve", "reject"])
                })
            }),
          context: context do
          Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.decide(
            context.agent_state.job_id,
            decision
          )
        end

        state(:unchanged)
        reply("lab.factory.decided", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "eve-software-factory-template",
      primary_agent: %{
        module: Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Recover a reviewed documentation patch into one draft PR and Slack receipt.",
      packages:
        ~w(jido ash_jido jido_chat jido_connect jido_connect_github jido_harness jido_realm jido_ui),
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
    Runtime.with_agent(
      Agent,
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
    Runtime.with_agent(
      Agent,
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

  def decide(id, %{"id" => id, "base" => base, "decision" => decision}) do
    with {:ok, %{base: ^base, status: :pending} = job} <- Ash.get(Job, id) do
      case decision do
        "approve" ->
          with {:ok, %{result: %{status: :approved}}} <-
                 Jido.Exec.run(Job.Jido.Approve, %{id: id}, %{}, max_attempts: 1) do
            {:ok, %{status: :approved}}
          end

        "reject" ->
          with {:ok, job} <- Ash.update(job, %{}, action: :reject_plan),
               do: {:ok, %{status: job.status}}
      end
    end
  end

  def command(id, %{operation: :triage, base: base}, _context) do
    case Ash.get(Job, id, not_found_error?: false) do
      {:ok, nil} ->
        with {:ok, %{issues: [%{number: number}]}} <-
               Connect.invoke(
                 Connect.GitHub,
                 "github.issue.list",
                 %{repo: "example/lab", state: "open"},
                 Fixture.github(id)
               ),
             {:ok, _} <- Ash.create(Job, %{id: id, issue_id: number, base: base}, action: :issue) do
          {:ok, %{id: id, issue_id: number, duplicate: false}}
        end

      {:ok, %{issue_id: number}} ->
        {:ok, %{id: id, issue_id: number, duplicate: true}}

      {:error, _} = error ->
        error
    end
  end

  def command(id, %{operation: :stage, prompt: prompt}, %{worktree: root, executable: executable}) do
    with {:ok, %{status: status} = job} when status in [:approved, :revision_requested] <-
           Ash.get(Job, id),
         {:ok, candidate} <- Checkout.implement(root, executable, job, prompt),
         {:ok, _} <- Ash.update(job, %{candidate: candidate}, action: :stage) do
      {:ok, %{candidate: candidate}}
    else
      {:ok, %Job{}} -> {:error, :plan_required}
      {:error, _} = error -> error
    end
  end

  def command(id, %{operation: :review}, %{worktree: root}) do
    with {:ok, %{status: :staged} = job} <- Ash.get(Job, id),
         {:ok, verdict} <- Checkout.grade(root, job),
         action = if(verdict.accepted, do: :accept_patch, else: :reject_patch),
         {:ok, _} <- Ash.update(job, %{}, action: action) do
      {:ok, verdict}
    end
  end

  def command(id, %{operation: :publish}, %{worktree: root}) do
    case Ash.get(Job, id) do
      {:ok, %{status: :published, draft_pr: number}} -> {:ok, %{number: number, replay: true}}
      {:ok, %{status: :reviewed} = job} -> publish(root, job)
      {:ok, _job} -> {:error, :review_required}
      {:error, _} = error -> error
    end
  end

  defp publish(root, job) do
    with {:ok, head} <- Checkout.current_head(root),
         true <- head == job.reviewed and head == job.test_commit,
         {:ok, pr} <-
           Connect.invoke(
             Connect.GitHub,
             "github.pull_request.create",
             %{
               repo: "example/lab",
               head: Checkout.branch(),
               base: "main",
               title: "Add setup instructions",
               draft: true,
               body: """
               Approved plan: Add setup instructions for issue ##{job.issue_id}.
               Base commit: #{job.base}
               Reviewed commit: #{job.reviewed}
               Tested commit: #{job.test_commit}
               Setup instructions present.
               """
             },
             Fixture.github(job.id)
           ),
         {:ok, _} <- Ash.update(job, %{draft_pr: pr.number}, action: :publish),
         {:ok, _} <-
           Chat.send_text(
             Fixture.slack(job.id),
             "C1",
             "Draft PR ##{pr.number} for #{head} (#{pr.url})",
             thread_id: "1700000000.000001"
           ) do
      {:ok, %{number: pr.number, replay: false}}
    else
      false -> {:error, :reviewed_head_changed}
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
