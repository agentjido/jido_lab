defmodule JidoLab.Experiments.Stigmergy.Topology do
  use Jido.Topology, name: "stigmergy"

  topology do
    schema Zoi.object(%{
             workers: Zoi.integer() |> Zoi.min(1) |> Zoi.max(99),
             environment_state: Zoi.any()
           })

    agents do
      agent :environment, JidoLab.Experiments.Stigmergy.Environment do
        initial_state(input(:environment_state))
      end

      group :workers, JidoLab.Experiments.Stigmergy.Worker do
        count(input(:workers))
      end
    end

    startup do
      concurrency(16)
    end
  end
end
