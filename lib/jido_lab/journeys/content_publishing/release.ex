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
    attribute(:source_digest, :string, allow_nil?: false, public?: true)
    attribute(:model_request, :string, allow_nil?: false, public?: true)
    attribute(:source_repo, :string, allow_nil?: false, public?: true)
    attribute(:source_tag, :string, allow_nil?: false, public?: true)
    attribute(:approved_digest, :string, public?: true)
    attribute(:client_id, :string, allow_nil?: false, public?: true)
    attribute(:first_room, :string, allow_nil?: false, public?: true)
    attribute(:second_room, :string, allow_nil?: false, public?: true)
    attribute(:first_message, :string, public?: true)
    attribute(:second_message, :string, public?: true)
    attribute(:second_pending, :boolean, allow_nil?: false, default: false, public?: true)
    attribute(:deleted, :boolean, default: false, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [
        :id,
        :run_id,
        :digest,
        :source_digest,
        :model_request,
        :source_repo,
        :source_tag,
        :client_id,
        :first_room,
        :second_room
      ],
      update: [:approved_digest, :first_message, :second_message, :second_pending, :deleted]
    ])
  end

  def start(id, filename) do
    SQLite.start(id, filename, [
      LoomStore.table(),
      """
      CREATE TABLE IF NOT EXISTS content_releases (
        id TEXT PRIMARY KEY NOT NULL, run_id TEXT NOT NULL, digest TEXT NOT NULL,
        source_repo TEXT NOT NULL, source_tag TEXT NOT NULL, source_digest TEXT NOT NULL, model_request TEXT NOT NULL,
        client_id TEXT NOT NULL, first_room TEXT NOT NULL, second_room TEXT NOT NULL,
        approved_digest TEXT, first_message TEXT, second_message TEXT,
        second_pending INTEGER NOT NULL, deleted INTEGER NOT NULL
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
