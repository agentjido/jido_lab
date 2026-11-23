defmodule Jido.Lab.Journeys.Commerce.Demand do
  use Jido.Action,
    name: "lab_demand_adjust",
    schema: Jido.Joi.object(%{delta: Jido.Joi.integer()})

  @impl true
  def run(%{delta: delta}, %{agent_state: state}) do
    {:ok, %{state | score: max(state.score + delta, 0)}}
  end
end
