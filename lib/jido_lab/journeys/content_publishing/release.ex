defmodule Jido.Lab.Journeys.ContentPublishing.Release do
  @moduledoc "Durable manifest approval and delivery identifiers."

  alias Jido.Lab.{LoomStore, SQLite}
  alias Jido.Lab.Journeys.ContentPublishing.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("content_releases")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:run_id, :string, allow_nil?: false, public?: true)
    attribute(:digest, :string, allow_nil?: false, public?: true)
    attribute(:approved_digest, :string, public?: true)
    attribute(:first_message, :string, public?: true)
    attribute(:second_message, :string, public?: true)
    attribute(:deleted, :boolean, default: false, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [:id, :run_id, :digest],
      update: [:approved_digest, :first_message, :second_message, :deleted]
    ])
  end

  def start(id, filename) do
    SQLite.start(id, filename, [
      LoomStore.table(),
      """
      CREATE TABLE IF NOT EXISTS content_releases (
        id TEXT PRIMARY KEY NOT NULL, run_id TEXT NOT NULL, digest TEXT NOT NULL,
        approved_digest TEXT, first_message TEXT, second_message TEXT, deleted INTEGER NOT NULL
      )
      """
    ])
  end
end

defmodule Jido.Lab.Journeys.ContentPublishing.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.Journeys.ContentPublishing.Release)
  end
end
