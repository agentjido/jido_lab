defmodule Jido.Lab.Journeys.AgentOperations.Worker.Probe do
  @moduledoc "A fixed worker probe with a regression in release 2."

  use Jido.Action,
    name: "rollout_worker_probe",
    schema: Jido.Joi.object(%{check: Jido.Joi.string(), release: Jido.Joi.integer()})

  @impl true
  def run(%{check: "queue", release: 2}, _context), do: {:error, :queue_probe_failed}
  def run(input, _context), do: {:ok, input}
end

defmodule Jido.Lab.Journeys.AgentOperations.Worker do
  @moduledoc "The two rollout definitions share a schema and run the same probe Action."

  use Jido.Agent, name: "lab_rollout_worker", vsn: 1

  alias Jido.Lab.Journeys.AgentOperations.Worker.Probe

  state do
    schema(Jido.Joi.object(%{}))
  end

  routes do
    signal_source("/lab/worker")

    route "ops.worker.probe", Probe, defaults: %{release: 1} do
      state(:unchanged)
      reply("ops.worker.reported", from: output())
    end
  end

  def release(1), do: definition()

  def release(2) do
    original = definition()
    [route] = original.routes
    %{original | vsn: 2, routes: [%{route | defaults: %{release: 2}}]}
  end

  def codec_options do
    catalog =
      Jido.Catalog.from_targets!(__MODULE__, :jido, %{
        {"agents/rollout-worker", 1} => __MODULE__,
        {"schemas/rollout-worker", 1} => definition().schema,
        {"actions/worker-probe", 1} => Probe,
        {"atoms/release", 1} => :release
      })

    [catalog: catalog, codec: Jido.Agent.Codec]
  end
end
