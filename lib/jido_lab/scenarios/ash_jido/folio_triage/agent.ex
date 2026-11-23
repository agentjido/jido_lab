defmodule Jido.Lab.FolioTriage.Agent do
  use Jido.Agent, name: "lab_folio_triage"

  alias Jido.Lab.FolioTriage.Item

  routes do
    signal_source("/lab/folio-triage")

    route "lab.folio.triage", Item.Jido.Triage, as: :triage do
      state(:unchanged)
      reply("lab.folio.triaged", from: output())
    end
  end
end
