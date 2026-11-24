defmodule Jido.Lab.Journeys.AgentOperations.Worker.Probe do
  @moduledoc "Reports the version 1 worker's probe result."

  use Jido.Action,
    name: "rollout_worker_probe",
    schema: Jido.Joi.object(%{check: Jido.Joi.string()})

  @impl true
  def run(%{check: check}, _context), do: {:ok, %{check: check, release: 1}}
end

defmodule Jido.Lab.Journeys.AgentOperations.Worker.ProbeV2 do
  @moduledoc "Reports the version 2 worker's probe result."

  use Jido.Action,
    name: "rollout_worker_probe_v2",
    schema: Jido.Joi.object(%{check: Jido.Joi.string()})

  @impl true
  def run(%{check: "queue"}, _context), do: {:error, :queue_probe_failed}
  def run(%{check: check}, _context), do: {:ok, %{check: check, release: 2}}
end

defmodule Jido.Lab.Journeys.AgentOperations.Worker.WaitProbe do
  @moduledoc "Waits for an external readiness observation with the same request ID."

  use Jido.Flow,
    name: "rollout_worker_wait_probe",
    schema: Jido.Joi.object(%{request: Jido.Joi.string()})

  flow do
    await("ready", event: "ops.worker.ready", match: %{request: input(:request)})
    output(result("ready"))
  end
end

defmodule Jido.Lab.Journeys.AgentOperations.Worker do
  @moduledoc "The two rollout definitions select the probe for their release."

  use Jido.Agent, name: "lab_rollout_worker", vsn: 1

  alias Jido.Agent.Route
  alias Jido.Lab.Journeys.AgentOperations.Worker.{Probe, ProbeV2, WaitProbe}

  require WaitProbe

  defmodule ProbeDeadline do
    use Jido.Flow, name: "rollout_worker_probe_deadline"

    flow do
      timer("deadline", after_ms: 150)
      output(%{status: :expired, fired_at: result("deadline", :fired_at)})
    end
  end

  state do
    schema(Jido.Joi.object(%{}))
  end

  routes do
    signal_source("/lab/worker")

    route "ops.worker.probe", Probe do
      state(:unchanged)
      reply("ops.worker.reported", from: output())
    end

    route "ops.worker.probe.wait", WaitProbe do
      state(:unchanged)
      reply("ops.worker.ready.report", from: output())
    end

    route "ops.worker.probe.deadline", ProbeDeadline do
      state(:unchanged)
      reply("ops.worker.probe.expired", from: output())
    end
  end

  def release(1), do: definition()

  def release(2) do
    original = definition()
    {:ok, handler} = Route.executable(ProbeV2)

    routes =
      Enum.map(original.routes, fn
        %{path: "ops.worker.probe"} = route -> %{route | handler: handler}
        route -> route
      end)

    %{original | vsn: 2, routes: routes}
  end

  def codec_options do
    catalog =
      Jido.Catalog.from_targets!(__MODULE__, :jido, %{
        {"agents/rollout-worker", 1} => __MODULE__,
        {"schemas/rollout-worker", 1} => definition().schema,
        {"actions/worker-probe", 1} => Probe,
        {"actions/worker-probe-v2", 1} => ProbeV2,
        {"flows/worker-wait-probe", 1} => WaitProbe,
        {"flows/worker-probe-deadline", 1} => ProbeDeadline
      })

    [catalog: catalog, codec: Jido.Agent.Codec]
  end
end
