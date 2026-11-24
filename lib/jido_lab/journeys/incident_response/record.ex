defmodule Jido.Lab.Journeys.IncidentResponse.Record do
  @moduledoc "Keeps the current incident owner, evidence, and remediation receipt."

  alias Jido.Lab.{LoomStore, SQLite}
  alias Jido.Lab.Journeys.IncidentResponse.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("lab_incidents")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, public?: true, allow_nil?: false)
    attribute(:run, :string, public?: true, allow_nil?: false)
    attribute(:owner, :string, default: "day-shift", public?: true)
    attribute(:revision, :integer, default: 1, public?: true)
    attribute(:reports, :map, default: %{}, public?: true)
    attribute(:obsolete, :map, public?: true)
    attribute(:receipt, :string, public?: true)
    attribute(:approved, :string, public?: true)
    attribute(:operation, :integer, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [:id, :run],
      update: [:owner, :revision, :reports, :obsolete, :receipt, :approved, :operation]
    ])
  end

  def start(id, file) do
    SQLite.start(id, file, [
      LoomStore.table(),
      """
      CREATE TABLE IF NOT EXISTS lab_incidents (
        id TEXT PRIMARY KEY NOT NULL, run TEXT NOT NULL, owner TEXT NOT NULL,
        revision INTEGER NOT NULL, reports TEXT NOT NULL, obsolete TEXT,
        receipt TEXT, approved TEXT, operation INTEGER
      )
      """
    ])
  end
end

defmodule Jido.Lab.Journeys.IncidentResponse.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.Journeys.IncidentResponse.Record)
  end
end
