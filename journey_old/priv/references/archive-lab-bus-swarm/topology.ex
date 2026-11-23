defmodule JidoLab.Experiments.BusSwarm.Topology do
  @moduledoc "One bus broadcasts work to a bounded group of agents."
  use Jido.Topology, name: "lab_bus_swarm"

  topology do
    schema Zoi.object(%{agent_count: Zoi.integer() |> Zoi.min(2) |> Zoi.max(100)})

    agents do
      group :workers, JidoLab.Experiments.BusSwarm.Worker do
        count(input(:agent_count))
      end
    end

    resources do
      bus(:work)
    end

    connections do
      subscribe(:workers, to: :work, path: "lab.work")
    end

    startup do
      concurrency(16)
    end
  end
end
