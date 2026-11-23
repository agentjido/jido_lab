defmodule Jido.Lab.TurnMemory.IncidentAgent do
  use Jido.Agent,
    name: "lab_turn_memory_incident",
    description: "Run and recover Lab agent operations",
    plugins: [Jido.AI.Agent.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 2, tools: 1]

  alias Jarvis.Alice.CognitiveProposal
  alias Jido.Connect.{Catalog, MCP}
  alias Jido.Lab.CliMcpCapability.Operation, as: StockCount
  alias Jido.Lab.ConnectSchemaDrift.Migrator, as: ToolMigration
  alias Jido.Lab.Journeys.AgentOperations.{JobQueue, McpTask, SwarmWorker}
  alias Jido.Signal.Bus

  state do
    schema(
      Jido.Joi.object(%{
        session: Jido.AI.Thread.Projection.schema(),
        accepted: Jido.Joi.integer() |> Jido.Joi.default(0),
        pending: Jido.Joi.list(Jido.Joi.string()) |> Jido.Joi.default([]),
        attempts: Jido.Joi.map() |> Jido.Joi.default(%{}),
        alerts: Jido.Joi.map() |> Jido.Joi.default(%{}),
        receipts: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  ai do
    reasoning Jido.AI.Reasoning.ReAct do
      limits do
        tool_calls(7)
        tool_rounds(2)
        model_calls(3)
        retries(0)
        elapsed_ms(10_000)
      end
    end

    tools do
      action(Jido.Lab.TurnMemory.ReadFile)
    end
  end

  routes do
    signal_source("/lab/agent-operations")

    route "lab.turn.reject", as: :reject do
      action %{reason: reason}, schema: Jido.Joi.object(%{reason: Jido.Joi.string()}) do
        {:error, Jido.Error.execution_error(reason)}
      end
    end

    route "lab.round_trip.request", as: :round_trip do
      action input,
        schema: Jido.Joi.object(%{request_id: Jido.Joi.string(), message: Jido.Joi.string()}),
        output_schema: Jido.Joi.map() do
        {:ok, input}
      end

      state(:unchanged)
      reply("lab.round_trip.reply", from: output())
    end

    route "lab.mcp_task.pause", as: :pause do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        context: context do
        McpTask.pause(id, context.task_options)
      end

      state(:unchanged)
      reply("lab.mcp_task.paused", from: output())
    end

    route "lab.mcp_task.resume", as: :resume do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        context: context do
        McpTask.resume(id, context.task_options)
      end

      state(:unchanged)
      reply("lab.mcp_task.resumed", from: output())
    end

    route "lab.job_recovery.enqueue", as: :enqueue do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}),
        context: context do
        state = context.agent_state

        pending =
          if Map.has_key?(state.receipts, id),
            do: state.pending,
            else: Enum.uniq(state.pending ++ [id])

        {:ok, %{state: %{state | pending: pending}, reply: %{pending: pending}}}
      end

      state(from: output(:state))
      reply("lab.job_recovery.queued", from: output(:reply))
    end

    route "lab.job_recovery.attempt", as: :attempt do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}),
        context: context do
        JobQueue.process_job(id, context.agent_state)
      end

      state(from: output(:state))
      reply("lab.job_recovery.attempted", from: output(:reply))
    end

    route "lab.mcp.search_tools", as: :search do
      action %{id: id}, schema: Jido.Joi.object(%{id: Jido.Joi.string()}) do
        case Catalog.search_items(id, modules: [MCP]) do
          results when is_list(results) -> {:ok, %{ids: Enum.map(results, & &1.item.id)}}
          {:error, _reason} = error -> error
        end
      end

      state(:unchanged)
      reply("lab.mcp.tools_found", from: output())
    end

    route "lab.mcp.describe_tool", as: :describe do
      action %{id: id}, schema: Jido.Joi.object(%{id: Jido.Joi.string()}) do
        with {:ok, item} <- Catalog.describe_item(id, modules: [MCP]), do: {:ok, %{item: item}}
      end

      state(:unchanged)
      reply("lab.mcp.tool_described", from: output())
    end

    route "lab.tool_migration.compare", as: :compare do
      action input,
        schema:
          Jido.Joi.object(%{
            "reference" => Jido.Joi.string(),
            "cents" => Jido.Joi.integer(),
            "currency" => Jido.Joi.string()
          }),
        context: context do
        ToolMigration.compare(context.store, context.connection_id, input)
      end

      state(:unchanged)
      reply("lab.tool_migration.compared", from: output())
    end

    route "lab.stock.record", as: :record do
      action args,
        schema: Jido.Joi.object(%{sku: Jido.Joi.string(), count: Jido.Joi.string()}),
        context: context do
        {:ok, StockCount.persist(context.directory, args)}
      end

      state(:unchanged)
      reply("lab.stock.result", from: output())
    end

    route "lab.jarvis.review_proposal", as: :review do
      action %{proposal: proposal}, schema: Jido.Joi.object(%{proposal: Jido.Joi.string()}) do
        {:ok, %{validation: CognitiveProposal.from_output(proposal)}}
      end

      state(:unchanged)
      reply("lab.jarvis.proposal_reviewed", from: output())
    end

    route "lab.swarm.publish", as: :publish_work do
      action %{task: task},
        schema: Jido.Joi.object(%{task: Jido.Joi.string()}),
        context: context do
        signal = SwarmWorker.work_signal!(%{task: task})

        with {:ok, [_record]} <- Bus.publish(context.bus, [signal]),
             do: {:ok, %{type: signal.type, id: signal.id}}
      end

      state(:unchanged)
      reply("lab.swarm.published", from: output())
    end
  end
end
