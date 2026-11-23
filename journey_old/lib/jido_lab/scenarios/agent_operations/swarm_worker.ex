defmodule Jido.Lab.Journeys.AgentOperations.SwarmWorker do
  use Jido.Agent,
    name: "lab_swarm_worker",
    plugins: [{Jido.Plugin.Bus.Client, %{path: "lab.swarm.work"}}]

  state do
    schema(
      Jido.Joi.object(%{task: Jido.Joi.string() |> Jido.Joi.nullable() |> Jido.Joi.default(nil)})
    )
  end

  routes do
    signal_source("/jido-lab/swarm")

    route "lab.swarm.work", as: :work do
      action %{task: task}, schema: Jido.Joi.object(%{task: Jido.Joi.string()}) do
        {:ok, %{task: task}}
      end
    end
  end
end
