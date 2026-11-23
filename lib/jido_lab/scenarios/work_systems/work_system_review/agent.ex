defmodule Jido.Lab.WorkSystemReview.Agent do
  use Jido.Agent, name: "lab_work_system_review"

  alias JidoWorkSystem.Scenarios.Scenario

  state do
    schema(Jido.Joi.object(%{cursor: Jido.Joi.integer() |> Jido.Joi.default(0)}))
  end

  routes do
    signal_source("/lab/work-system-review")

    route "lab.work_review.advance", as: :advance do
      action %{},
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), result: Jido.Joi.any()}),
        context: context do
        cursor = context.agent_state.cursor

        case advance(context.story, cursor, []) do
          {:choice, next, _choices, _events} = review ->
            {:ok, %{state: %{cursor: next}, result: review}}

          {:complete, _events} = review ->
            {:ok, %{state: %{cursor: cursor}, result: review}}

          {:error, _reason} = error ->
            error
        end
      end

      state(from: output(:state))
      reply("lab.work_review.advanced", from: output())
    end

    route "lab.work_review.decide", as: :decide do
      action %{choice: choice},
        schema: Jido.Joi.object(%{choice: Jido.Joi.string()}),
        output_schema:
          Jido.Joi.object(%{
            state: Jido.Joi.map(),
            beat: Jido.Joi.atom(),
            status: Jido.Joi.atom()
          }),
        context: context do
        cursor = context.agent_state.cursor

        case Scenario.choose(context.story, cursor, choice) do
          {:beat, beat, :running} ->
            {:ok, %{state: %{cursor: cursor + 1}, beat: beat, status: :running}}

          {:beat, beat, :ended} ->
            {:ok, %{state: %{cursor: cursor}, beat: beat, status: :ended}}

          {:error, _reason} = error ->
            error
        end
      end

      state(from: output(:state))
      reply("lab.work_review.decided", from: output())
    end
  end

  defp advance(story, cursor, events) do
    case Scenario.next(story, cursor) do
      {:beat, beat} -> advance(story, cursor + 1, [beat | events])
      {:choice, choices} -> {:choice, cursor, choices, events}
      :complete -> {:complete, events}
      other -> {:error, other}
    end
  end
end
