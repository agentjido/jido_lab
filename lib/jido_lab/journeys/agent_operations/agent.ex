defmodule Jido.Lab.Journeys.AgentOperations.Agent do
  @moduledoc "Controls worker rollouts and scoped connector operations."

  use Jido.Agent, name: "lab_rollout_operator", plugins: [Jido.AI.Agent.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 1, tools: 1]

  alias Jido.Joi
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.AgentOperations.{Connector, Rollout}

  state do
    schema(Joi.object(%{rollout_id: Joi.string()}))
  end

  ai do
    reasoning(ReAct)

    tools do
      action(Connector.RotateLease)
      action(Rollout.ProbeCanary)
    end
  end

  routes do
    signal_source("/lab/agent-operations")

    route "ops.rollout.stage" do
      action %{}, context: context do
        Rollout.stage(context.agent_state.rollout_id, context.rollout_services.realm)
      end

      state(:unchanged)
      reply("ops.rollout.staged", from: output())
    end

    route "ops.rollout.approve" do
      action %{"input" => %{"digest" => digest}},
        schema: Joi.object(%{"input" => Joi.object(%{"digest" => Joi.string()})}),
        context: context do
        Rollout.approve(context.agent_state.rollout_id, digest)
      end

      state(:unchanged)
      reply("ops.rollout.approved", from: output())
    end

    route "ops.rollout.replace" do
      action %{operation: operation},
        schema: Joi.object(%{operation: Joi.enum(["advance", "rollback"])}),
        context: context do
        Rollout.apply(context.agent_state.rollout_id, operation, context.rollout_services)
      end

      state(:unchanged)
      reply("ops.rollout.replaced", from: output())
    end

    route "ops.rollout.stale-replacement" do
      action %{}, context: context do
        Rollout.probe_stale_replacement(context.rollout_services)
      end

      state(:unchanged)
      reply("ops.rollout.unchanged", from: output())
    end

    route "ops.job.inspect" do
      action %{}, context: context do
        Rollout.inspect_canary(context)
      end

      state(:unchanged)
      reply("ops.job.inspected", from: output())
    end

    route "ops.job.complete" do
      action %{activation: activation},
        schema: Joi.object(%{activation: Joi.string()}),
        context: context do
        Rollout.complete(context.agent_state.rollout_id, activation, context.rollout_services)
      end

      state(:unchanged)
      reply("ops.job.receipt", from: output())
    end

    route "ops.connector.start" do
      action %{tenant: tenant}, schema: Joi.object(%{tenant: Joi.string()}), context: context do
        Connector.start(context.agent_state.rollout_id, tenant, context.provider)
      end

      state(:unchanged)
      reply("ops.connector.waiting", from: output())
    end

    route "ops.connector.rotate" do
      action %{"input" => %{"tenant" => tenant, "operation" => operation}},
        schema:
          Joi.object(%{
            "input" => Joi.object(%{"tenant" => Joi.string(), "operation" => Joi.string()})
          }),
        context: context do
        Connector.rotate_from_view(tenant, operation, context)
      end

      state(:unchanged)
      reply("ops.connector.rotated", from: output())
    end

    route "ops.connector.complete" do
      action %{tenant: tenant, operation: operation, record: record, receipt: receipt},
        schema:
          Joi.object(%{
            tenant: Joi.string(),
            operation: Joi.string(),
            record: Joi.integer(),
            receipt: Joi.string()
          }),
        context: context do
        Connector.complete(
          context.agent_state.rollout_id,
          context.callback_tenant,
          %{tenant: tenant, operation: operation, record: record, receipt: receipt}
        )
      end

      state(:unchanged)
      reply("ops.connector.receipt", from: output())
    end
  end
end
