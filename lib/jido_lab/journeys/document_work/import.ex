defmodule Jido.Lab.Journeys.DocumentWork.Import do
  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.DocumentWork.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("attachment_imports")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, public?: true, allow_nil?: false)
    attribute(:ref, :map, public?: true, allow_nil?: false)
    attribute(:digest, :string, public?: true)
    attribute(:completed, :boolean, public?: true, default: false)
  end

  actions do
    defaults([:read, create: [:id, :ref], update: [:digest, :completed]])
  end

  def start(id, file) do
    SQLite.start(id, file, [
      """
      CREATE TABLE IF NOT EXISTS attachment_imports (
        id TEXT PRIMARY KEY NOT NULL, ref TEXT NOT NULL, digest TEXT, completed INTEGER NOT NULL
      )
      """
    ])
  end
end
