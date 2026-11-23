defmodule JidoLab.Experiments.RoundTrip.Topology do
  @moduledoc "One leader and a worker group exchange signals through one bus."
  use Jido.Topology, name: "round_trip"

  topology do
    schema Zoi.object(%{worker_count: Zoi.integer() |> Zoi.min(1) |> Zoi.max(99)})

    agents do
      agent :leader, JidoLab.Experiments.RoundTrip.Agent do
        initial_state(%{role: "leader"})
      end

      group :workers, JidoLab.Experiments.RoundTrip.Agent do
        count(input(:worker_count))
      end
    end

    resources do
      bus(:work)
    end

    connections do
      subscribe(:workers, to: :work, path: "lab.round_trip.request")
      subscribe(:leader, to: :work, path: "lab.round_trip.reply")
    end

    startup do
      concurrency(16)
    end
  end
end
