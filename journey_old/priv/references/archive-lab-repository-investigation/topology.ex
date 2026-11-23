defmodule JidoLab.Experiments.RepositoryInvestigation.Topology do
  use Jido.Topology, name: "repository_investigation"
  alias JidoLab.Experiments.RepositoryInvestigation

  topology do
    schema Zoi.object(%{source_state: Zoi.any(), coordinator_state: Zoi.any()})

    agents do
      agent :coordinator, RepositoryInvestigation.Coordinator do
        initial_state(input(:coordinator_state))
      end

      agent(:analyst, RepositoryInvestigation.Analyst)

      agent :retriever, RepositoryInvestigation.Retriever do
        initial_state(input(:source_state))
      end

      agent :reviewer, RepositoryInvestigation.Reviewer do
        initial_state(input(:source_state))
      end
    end

    relationships do
      owns(:coordinator, :analyst)
      owns(:coordinator, :reviewer)
      owns(:analyst, :retriever)
    end

    startup do
      concurrency(4)
    end
  end
end
