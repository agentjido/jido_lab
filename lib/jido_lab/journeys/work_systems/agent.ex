defmodule Jido.Lab.Journeys.WorkSystems.Agent do
  @moduledoc "Coordinates work cells and operator approvals."

  use Jido.Agent, name: "lab_stockroom", plugins: [Jido.AI.Agent.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 1]

  alias Jido.{Holon, Joi}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.WorkSystems.{Approval, Cell, Store}

  state do
    schema(Joi.object(%{stockroom: Joi.string()}))
  end

  ai do
    reasoning(ReAct)
  end

  routes do
    signal_source("/lab/stockroom")

    route "stockroom.reserve" do
      action %{item: item, cost: cost},
        schema:
          Joi.object(%{item: Joi.enum(["bearings", "belts"]), cost: Joi.integer() |> Joi.min(1)}),
        context: context do
        Cell.reserve(context.agent_state.stockroom, item, cost, context)
      end

      state(:unchanged)
      reply("stockroom.reserved", from: output())
    end

    route "stockroom.budget.reduce" do
      action %{limit: amount},
        schema: Joi.object(%{limit: Joi.integer() |> Joi.min(0)}),
        context: context do
        with {:ok, budget} <- Store.lower_budget(context.agent_state.stockroom, amount) do
          {:ok, Map.take(budget, [:amount, :revision])}
        end
      end

      state(:unchanged)
      reply("stockroom.budget.reduced", from: output())
    end

    route "stockroom.recover" do
      action %{}, context: context do
        %{cells: cells, options: options} = context.stockroom_services
        Cell.recover(context.agent_state.stockroom, cells, options)
      end

      state(:unchanged)
      reply("stockroom.recovered", from: output())
    end

    route "stockroom.budget.approve" do
      flow schema:
             Joi.object(%{
               "input" => Joi.object(%{"entry" => Joi.string(), "revision" => Joi.integer()})
             }) do
        step "resolve_approval_cell", request <- input("input"), inline: [context: context] do
          entry = request["entry"]
          revision = request["revision"]
          stockroom = context.agent_state.stockroom

          with {:ok, %{cell_id: cell_id}} <- Store.fetch(stockroom, entry),
               {_, cell} <-
                 Enum.find(context.stockroom_services.cells, fn {_item, cell} ->
                   cell.id == cell_id
                 end) do
            {:ok, %{stockroom: stockroom, entry: entry, revision: revision, cell: cell}}
          else
            nil -> {:error, :unknown_cell}
            {:error, _} = error -> error
          end
        end

        step "approve_reservation", request <- result("resolve_approval_cell") do
          with {:ok, entry} <- Store.approve(request.stockroom, request.entry, request.revision),
               do: {:ok, Map.put(request, :phase, entry.phase)}
        end

        step "wake_approved_cell",
             approved <- result("approve_reservation"),
             inline: [context: context] do
          wake =
            if approved.phase == "spent",
              do: :ok,
              else: Holon.wake(approved.cell, context.stockroom_services.options)

          with :ok <- wake do
            {:ok, %{entry: approved.entry, approved_revision: approved.revision}}
          end
        end

        output(result("wake_approved_cell"))
      end

      state(:unchanged)
      reply("stockroom.budget.approved", from: output())
    end

    route "stockroom.playbook.open" do
      action %{}, context: context do
        Approval.open(context.agent_state.stockroom)
      end

      state(:unchanged)
      reply("stockroom.playbook.waiting", from: output())
    end

    route "stockroom.playbook.approve" do
      action %{"input" => %{"run" => run, "wait" => wait}},
        schema:
          Joi.object(%{"input" => Joi.object(%{"run" => Joi.string(), "wait" => Joi.string()})}),
        context: context do
        Approval.approve(context.agent_state.stockroom, run, wait)
      end

      state(:unchanged)
      reply("stockroom.playbook.completed", from: output())
    end
  end
end
