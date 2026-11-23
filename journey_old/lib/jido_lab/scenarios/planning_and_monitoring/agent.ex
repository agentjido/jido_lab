defmodule Jido.Lab.DurableGoalsCoach.Agent do
  use Jido.Agent, name: "lab_durable_goals_coach", plugins: [Jido.Plugin.Timer]

  alias Jido.Lab.Journeys.PlanningAndMonitoring.{Inventory, Reminder, Weather}

  state do
    schema(
      Jido.Joi.object(%{
        goal: Jido.Joi.string() |> Jido.Joi.default(""),
        reminder: Jido.Joi.map() |> Jido.Joi.default(%{}),
        revision: Jido.Joi.integer() |> Jido.Joi.default(0),
        quantities: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  routes do
    signal_source("/lab/goals-coach")

    route "lab.goals_coach.change", as: :change do
      action %{goal: goal},
        schema: Jido.Joi.object(%{goal: Jido.Joi.string()}),
        context: context do
        case String.trim(goal) do
          "" -> {:error, Jido.Error.validation_error("Goal cannot be blank")}
          trimmed -> {:ok, %{context.agent_state | goal: trimmed}}
        end
      end
    end

    route "lab.goals_coach.check_in", as: :check_in do
      action %{}, context: context do
        {:ok, %{prompt: "Ask about progress toward this goal: #{context.agent_state.goal}"}}
      end

      state(:unchanged)
      reply("lab.goals_coach.prompt", from: output())
    end

    route "lab.voice.transcript", as: :transcript do
      action input,
        schema: Jido.Joi.object(%{text: Jido.Joi.string(), final: Jido.Joi.boolean()}),
        context: context do
        Reminder.hear(context, input)
      end
    end

    route "lab.voice.reminder_due", as: :due do
      action input,
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        context: context do
        Reminder.deliver(context.agent_state, input)
      end
    end

    route "lab.weather.brief", as: :brief do
      action input,
        schema:
          Jido.Joi.object(%{
            units: Jido.Joi.enum([:metric, :imperial]),
            forecast: Jido.Joi.map()
          }) do
        Weather.brief(input)
      end

      state(:unchanged)
      reply("lab.weather.briefed", from: output())
    end

    route "lab.inventory.snapshot", as: :observe do
      action input,
        schema:
          Jido.Joi.object(%{
            revision: Jido.Joi.integer(),
            quantities: Jido.Joi.map(Jido.Joi.string(), Jido.Joi.integer())
          }),
        context: context do
        Inventory.observe(context.agent_state, input, context.alert_receiver)
      end
    end

    route "lab.map_routing.find", as: :find do
      action input,
        schema:
          Jido.Joi.object(%{
            from: Jido.Joi.atom(),
            to: Jido.Joi.atom(),
            closed: Jido.Joi.list(Jido.Joi.list(Jido.Joi.atom()))
          }) do
        {:ok, Jido.Lab.MapRouting.Roads.find(input)}
      end

      state(:unchanged)
      reply("lab.map_routing.found", from: output())
    end

    route "lab.nonogram.solve", as: :solve do
      action input,
        schema:
          Jido.Joi.object(%{
            rows: Jido.Joi.list(Jido.Joi.list(Jido.Joi.integer() |> Jido.Joi.min(1))),
            columns: Jido.Joi.list(Jido.Joi.list(Jido.Joi.integer() |> Jido.Joi.min(1)))
          }) do
        {:ok, Jido.Lab.NonogramSolver.Puzzle.solve(input)}
      end

      state(:unchanged)
      reply("lab.nonogram.solved", from: output())
    end
  end
end
