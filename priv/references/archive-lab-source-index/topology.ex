defmodule JidoLab.Experiments.SourceIndex.Topology do
  use Jido.Topology, name: "source_index"
  alias JidoLab.Experiments.SourceIndex

  topology do
    schema Zoi.object(%{files: Zoi.list(Zoi.map()), coordinator: Zoi.map()})

    agents do
      agent :coordinator, SourceIndex.Coordinator do
        initial_state(input(:coordinator))
      end

      group :files, SourceIndex.FileActor do
        members(input(:files))
        key_by(:path)

        initial_state(%{
          file: %{
            id: member(:id),
            path: member(:path),
            source: member(:source),
            error: member(:error),
            bytes: member(:bytes),
            sha256: member(:sha256)
          }
        })
      end
    end

    relationships do
      owns(:coordinator, :files)
    end

    startup do
      concurrency(16)
      max_agents(1025)
    end
  end
end
