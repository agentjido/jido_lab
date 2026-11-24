defmodule Jido.Lab.Journeys.AgentOperations.Record do
  @moduledoc "Tracks a pending job and its approved rollout across worker activations."

  alias Jido.Lab.{LoomStore, SQLite}
  alias Jido.Lab.Journeys.AgentOperations.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("worker_rollouts")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:candidate, :string, allow_nil?: false, public?: true)
    attribute(:rollback, :string, allow_nil?: false, public?: true)
    attribute(:run_id, :string, allow_nil?: false, public?: true)
    attribute(:phase, :string, default: "staged", public?: true)
    attribute(:completed_by, :string, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [:id, :candidate, :rollback, :run_id],
      update: [:phase, :completed_by]
    ])
  end

  def start(id, database) do
    SQLite.start(id, database, [
      LoomStore.table(),
      """
      CREATE TABLE IF NOT EXISTS worker_rollouts (
        id TEXT PRIMARY KEY NOT NULL, candidate TEXT NOT NULL, rollback TEXT NOT NULL,
        run_id TEXT NOT NULL,
        phase TEXT NOT NULL, completed_by TEXT
      )
      """
    ])
  end
end

defmodule Jido.Lab.Journeys.AgentOperations.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.Journeys.AgentOperations.Record)
    resource(Jido.Lab.Journeys.AgentOperations.ConnectorJob)
  end
end
