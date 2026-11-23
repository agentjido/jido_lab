defmodule Jido.Lab.Journeys.SoftwareDelivery.Agent do
  use Jido.Agent,
    name: "lab_software_delivery",
    plugins: [Jido.AI.Agent.Plugin, Jido.Realm.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 2]
  alias Jido.Lab.Journeys.SoftwareDelivery.{Factory, Incident, IssueRequest}
  alias Jido.Lab.Runtime
  alias Jido.Lab.CalculatorRepair.{CalculatorTools, OfflineClient}
  alias Jido.Lab.IndependentPatchAcceptance.Verdict
  alias Jido.Lab.RecoverCodingJob.Job

  @tools ~w(load_skill load_skill_resource read_file edit_file run_shell)

  state do
    schema(
      Jido.Joi.object(%{
        session: Jido.AI.Thread.Projection.schema(),
        session_id: Jido.Joi.string() |> Jido.Joi.optional(),
        job_id: Jido.Joi.string() |> Jido.Joi.optional()
      })
    )
  end

  realms do
    realm(:incident, profile: :files)
  end

  ai do
    reasoning Jido.AI.Reasoning.ReAct do
      limits do
        tool_rounds(6)
        elapsed_ms(30_000)
      end
    end
  end

  routes do
    signal_source("/lab/software-delivery")

    route "lab.coding_cli.start", as: :start do
      action %{prompt: prompt},
        schema: Jido.Joi.object(%{prompt: Jido.Joi.string()}),
        context: context do
        case Jido.Harness.Run.start(:opencode, Map.put(context.run_options, :prompt, prompt)) do
          {:ok, run_id} -> {:ok, %{run_id: run_id}}
          {:error, _} = error -> error
        end
      end

      state(:unchanged)
      reply("lab.coding_cli.started", from: output())
    end

    route "lab.coding_job.stage", as: :stage do
      action input,
        schema:
          Jido.Joi.object(%{
            id: Jido.Joi.string(),
            artifact: Jido.Joi.string(),
            artifact_digest: Jido.Joi.string()
          }) do
        persist_job(Job.Jido.Stage, input)
      end

      state(:unchanged)
      reply("lab.coding_job.staged", from: output())
    end

    route "lab.coding_job.accept", as: :accept do
      action input,
        schema:
          Jido.Joi.object(%{
            id: Jido.Joi.string(),
            reviewed_revision: Jido.Joi.string(),
            reviewed_digest: Jido.Joi.string()
          }) do
        persist_job(Job.Jido.Accept, input)
      end

      state(:unchanged)
      reply("lab.coding_job.accepted", from: output())
    end

    route "lab.patch_acceptance.record", as: :record do
      action input,
        schema: Jido.Joi.object(%{commit_sha: Jido.Joi.string(), accepted: Jido.Joi.boolean()}) do
        case Jido.Exec.run(Verdict.Jido.Record, input, %{}, max_attempts: 1) do
          {:ok, %{result: record}} ->
            {:ok, %{id: record.id}}

          {:error, reason} ->
            {:error, Jido.Error.execution_error("Verdict write failed", reason: reason)}
        end
      end

      state(:unchanged)
      reply("lab.patch_acceptance.recorded", from: output())
    end

    route "lab.coding_session.deny" do
      action %{"input" => request},
        schema:
          Jido.Joi.object(%{"input" => Jido.Joi.object(%{"request_id" => Jido.Joi.string()})}),
        context: context do
        %{"request_id" => request_id} = request
        session_id = context.agent_state.session_id

        case Jido.Harness.Session.respond_approval(session_id, request_id, :deny) do
          :ok ->
            {:ok, %{decision: :denied}}

          {:error, reason} ->
            {:error, Jido.Error.execution_error("Denial failed", reason: reason)}
        end
      end

      state(:unchanged)
      reply("lab.coding_session.denied", from: output())
    end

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
        Factory.command(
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
        Factory.decide(
          context.agent_state.job_id,
          decision
        )
      end

      state(:unchanged)
      reply("lab.factory.decided", from: output())
    end

    route "jido.chat.message.received" do
      action input,
        schema:
          Jido.Joi.object(%{
            "mentioned" => Jido.Joi.boolean(),
            "text" => Jido.Joi.string(),
            "thread_id" => Jido.Joi.string()
          }) do
        IssueRequest.resolve_issue(input)
      end

      state(:unchanged)
      reply("lab.slack_code.resolved", from: output())
    end

    route "lab.incident_investigation.alert", as: :alert do
      action input,
        schema:
          Jido.Joi.object(%{
            alert: Jido.Joi.literal("latency.p95"),
            above_ms: Jido.Joi.number()
          }),
        context: context do
        Incident.investigate(context, input)
      end

      state(:unchanged)
      reply("lab.incident_investigation.diagnosed", from: output())
    end
  end

  def with_fixture(run, opts \\ []) do
    {bindings, opts} =
      Keyword.pop(opts, :bindings, %{incident: [root: System.tmp_dir!(), grants: []]})

    opts = Keyword.put(opts, :plugin_runtime_options, [{Jido.Realm.Plugin, bindings: bindings}])
    Runtime.with_agent(__MODULE__, run, opts)
  end

  defp persist_job(action, params) do
    case Jido.Exec.run(action, params, %{}, max_attempts: 1) do
      {:ok, %{result: result}} ->
        {:ok, Map.take(result, [:status, :artifact, :artifact_digest])}

      {:error, reason} ->
        {:error, Jido.Error.execution_error("Job update rejected", reason: reason)}
    end
  end

  def repair_calculator(id, shell) do
    signal = request_signal!(%{input: "$jido Repair and verify the VFS calculator."})

    context = %{
      jido_ai_inference_client: OfflineClient,
      jido_ai_tool_sources: [CalculatorTools.source(id, shell)]
    }

    with_fixture(fn agent ->
      with {:ok, result} <- Runtime.call(agent, signal, context: context, timeout: 35_000),
           {:ok, output, tools} <- check_result(result) do
        {:ok, output, tools, signal.type}
      end
    end)
  end

  defp check_result(%{status: :completed, output: output, tool_attempts: attempts}) do
    tools = for %{tool_name: name, status: :ok} <- attempts, do: name

    if tools == @tools and length(attempts) == length(@tools) do
      {:ok, output, tools}
    else
      {:error, {:unexpected_calculator_tools, Enum.map(attempts, &{&1.tool_name, &1.error})}}
    end
  end

  defp check_result(result) do
    failures =
      for %{tool_name: name, status: :error, error: error} <- result.tool_attempts,
          do: {name, error}

    {:error, {:calculator_turn_failed, result.status, result.reason, failures}}
  end
end
