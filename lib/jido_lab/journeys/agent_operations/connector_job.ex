defmodule Jido.Lab.Journeys.AgentOperations.ConnectorJob do
  alias Jido.Lab.{LoomStore, SQLite}
  alias Jido.Lab.Journeys.AgentOperations.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("connector_jobs")
  end

  attributes do
    attribute(:tenant, :string, primary_key?: true, public?: true, allow_nil?: false)
    attribute(:operation, :string, public?: true, allow_nil?: false)
    attribute(:connection_id, :string, public?: true, allow_nil?: false)
    attribute(:provider_record, :integer, public?: true, allow_nil?: false)
    attribute(:run, :string, public?: true, allow_nil?: false)
    attribute(:rotated, :boolean, public?: true, default: false)
    attribute(:receipt, :string, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [:tenant, :operation, :provider_record, :connection_id, :run],
      update: [:rotated, :receipt]
    ])
  end

  def start(id, file) do
    SQLite.start(id, file, [
      LoomStore.table(),
      """
      CREATE TABLE connector_jobs (
        tenant TEXT PRIMARY KEY NOT NULL, operation TEXT NOT NULL,
        provider_record INTEGER NOT NULL, connection_id TEXT NOT NULL, run TEXT NOT NULL,
        rotated INTEGER NOT NULL, receipt TEXT
      )
      """
    ])
  end
end
