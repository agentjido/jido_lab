defmodule Jido.Lab.Journeys.WorkspaceWork.Agent do
  use Jido.Agent,
    name: "lab_workspace_work",
    plugins: [Jido.AI.Agent.Plugin, Jido.Realm.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 2, tools: 1]

  alias Jido.AI.Skill
  alias Jido.Lab.AgentRegistry.{ReadGuide, WriteDraft}
  alias Jido.Lab.{Runtime, Workspace}
  alias Jido.Lab.Journeys.WorkspaceWork.DecisionLog
  alias Jido.Realm.Host, as: Realm
  alias Jido.Realm.Host.Error
  alias JidoWork.SkillPackage, as: Package

  state do
    schema(Jido.Joi.object(%{session: Jido.AI.Thread.Projection.schema()}))
  end

  realms do
    realm(:notes, profile: :files)
  end

  ai do
    reasoning Jido.AI.Reasoning.ReAct do
      limits do
        tool_calls(1)
        tool_rounds(1)
        model_calls(2)
        retries(0)
        elapsed_ms(15_000)
      end
    end

    tools do
      action(ReadGuide)
      action(WriteDraft)
    end
  end

  routes do
    signal_source("/lab/workspace-work")

    route "lab.skill.load", as: :load do
      action %{name: name},
        schema: Jido.Joi.object(%{name: Jido.Joi.string()}),
        context: context do
        with {:ok, skill} <- Skill.load(context.roots, name),
             {:ok, resources} <- Package.resource_manifest(context.roots, name) do
          {:ok, %{skill: skill, resources: resources}}
        end
      end

      state(:unchanged)
      reply("lab.skill.loaded", from: output())
    end

    route "lab.skill.read_reference", as: :read_reference do
      action %{name: name, path: path},
        schema: Jido.Joi.object(%{name: Jido.Joi.string(), path: Jido.Joi.string()}),
        context: context do
        case Package.load_resource(context.roots, name, path) do
          {:ok, resource} -> {:ok, %{decision: :read, resource: resource}}
          {:error, :path_traversal_rejected} -> {:ok, %{decision: :outside_package}}
          error -> error
        end
      end

      state(:unchanged)
      reply("lab.skill.reference_checked", from: output())
    end

    route "lab.workspace.command", as: :command do
      action %{command: command},
        schema: Jido.Joi.object(%{command: Jido.Joi.string()}),
        context: context do
        case Workspace.execute(context.workspace, command) do
          {:error, %Error{code: :policy_denied}} -> {:ok, %{decision: :denied}}
          result -> {:error, {:expected_policy_denial, result}}
        end
      end

      state(:unchanged)
      reply("lab.workspace.command_checked", from: output())
    end

    route "lab.report.copy", as: :copy do
      action %{}, context: context do
        case Jido.Lab.Workspace.execute(
               context.workspace,
               "cp /input.txt /report.txt"
             ) do
          {:ok, %{exit_status: 0}} -> {:ok, %{}}
          {:ok, result} -> {:error, {:command_failed, result.exit_status}}
          {:error, _} = error -> error
        end
      end

      state(:unchanged)
    end

    route "lab.board.post", as: :post do
      action %{observation: observation},
        schema: Jido.Joi.object(%{observation: Jido.Joi.string()}),
        context: context do
        with :ok <- Realm.write(context.workspace, "/observer.txt", observation) do
          {:ok, %{observation: observation}}
        end
      end

      state(:unchanged)
      reply("lab.board.posted", from: output())
    end

    route "lab.board.review", as: :review do
      action %{}, context: context do
        with {:ok, observation} <- Realm.read(context.workspace, "/observer.txt"),
             :ok <- Realm.write(context.workspace, "/reviewer.txt", "Reviewed: " <> observation) do
          {:ok, %{observation: observation}}
        end
      end

      state(:unchanged)
      reply("lab.board.reviewed", from: output())
    end

    route "lab.decision_log.build", as: :build do
      action %{}, context: context do
        DecisionLog.write_log(context)
      end

      state(:unchanged)
      reply("lab.decision_log.built", from: output())
    end

    route "lab.decision_log.extract", as: :extract do
      action %{}, context: context do
        with {:ok, %{content: transcript}} <-
               Jido.Realm.file(context, :notes, :read, "transcript.txt") do
          Jido.Lab.LocalDecisionLog.FollowUp.extract(transcript)
        end
      end

      state(:unchanged)
      reply("lab.decision_log.extracted", from: output())
    end

    route "lab.decision_log.propose", as: :propose do
      action input,
        schema: Jido.Joi.object(%{day: Jido.Joi.string()}),
        context: context do
        Jido.Lab.LocalDecisionLog.DecisionPolicy.propose(context, input)
      end

      state(:unchanged)
      reply("lab.decision_log.proposal", from: output())
    end

    route "lab.decision_log.revise", as: :revise do
      action input,
        schema: Jido.Joi.object(%{day: Jido.Joi.string(), source: Jido.Joi.string()}),
        context: context do
        Jido.Lab.LocalDecisionLog.DecisionPolicy.revise(context, input)
      end

      state(:unchanged)
      reply("lab.decision_log.revision", from: output())
    end
  end

  def with_fixture(run) do
    with {:ok, store} <- Jido.Realm.Memory.start_link([]) do
      try do
        Runtime.with_agent(__MODULE__, run,
          plugin_runtime_options: [
            {Jido.Realm.Plugin, bindings: %{notes: [backend: {Jido.Realm.Memory, store}]}}
          ]
        )
      after
        GenServer.stop(store)
      end
    end
  end
end
