defmodule Jido.Lab.DurableGoalsCoach.Agent do
  use Jido.Agent, name: "lab_durable_goals_coach"

  state do
    schema(Jido.Joi.object(%{goal: Jido.Joi.string()}))
  end

  routes do
    signal_source("/lab/goals-coach")

    route "lab.goals_coach.change", as: :change do
      action %{goal: goal}, schema: Jido.Joi.object(%{goal: Jido.Joi.string()}) do
        case String.trim(goal) do
          "" -> {:error, Jido.Error.validation_error("Goal cannot be blank")}
          trimmed -> {:ok, %{goal: trimmed}}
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
  end
end
