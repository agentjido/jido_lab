defmodule Jido.Lab.Journeys.WorkSystems.Agent do
  @moduledoc "Coordinates work cells and operator approvals."

  use Jido.Agent, name: "lab_stockroom"

  alias Jido.{Holon, Joi}
  alias Jido.Lab.Journeys.WorkSystems.{Approval, Cell, Store}

  state do
    schema(Joi.object(%{stockroom: Joi.string()}))
  end

  routes do
    signal_source("/lab/stockroom")

    route "stockroom.reserve" do
      action %{item: item, cost: cost},
        schema:
          Joi.object(%{item: Joi.enum(["bearings", "belts"]), cost: Joi.integer() |> Joi.min(1)}),
        context: context do
        Cell.start(
          context.stockroom_services.cells[item],
          context.stockroom_services.options,
          cost
        )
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
        results = Cell.recover(context.agent_state.stockroom, cells, options)

        with true <- Enum.all?(results, &match?({:ok, _pid}, &1)) do
          {:ok, %{queued_cells: length(results)}}
        else
          false -> {:error, :cell_recovery_failed}
        end
      end

      state(:unchanged)
      reply("stockroom.recovered", from: output())
    end

    route "stockroom.budget.approve" do
      action %{"input" => %{"entry" => entry, "revision" => revision}},
        schema:
          Joi.object(%{
            "input" => Joi.object(%{"entry" => Joi.string(), "revision" => Joi.integer()})
          }),
        context: context do
        %{cells: cells, options: options} = context.stockroom_services

        with {:ok, queued} <- Store.approve(context.agent_state.stockroom, entry, revision),
             {_, cell} <- Enum.find(cells, fn {_item, cell} -> cell.id == queued.cell_id end),
             :ok <- Holon.wake(cell, options) do
          {:ok, %{entry: queued.id, approved_revision: revision}}
        else
          nil -> {:error, :unknown_cell}
          {:error, _} = error -> error
        end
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
