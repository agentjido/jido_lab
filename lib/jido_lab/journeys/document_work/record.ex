defmodule Jido.Lab.Journeys.DocumentWork.Record do
  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.DocumentWork.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("document_reviews")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:message, :string, public?: true, allow_nil?: false)
    attribute(:comment, :string, public?: true, allow_nil?: false, constraints: [trim?: false])
    attribute(:document, :string, public?: true)
    attribute(:base, :string, public?: true)
    attribute(:digest, :string, public?: true)
    attribute(:prepared, :map, public?: true)
    attribute(:approved_digest, :string, public?: true)
    attribute(:published, :string, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [:id, :message, :comment],
      update: [:document, :base, :digest, :prepared, :approved_digest, :published]
    ])
  end

  def start(id, file) do
    SQLite.start(id, file, [
      """
      CREATE TABLE document_reviews (
        id TEXT PRIMARY KEY NOT NULL, message TEXT NOT NULL, comment TEXT NOT NULL,
        document TEXT, base TEXT, digest TEXT, prepared TEXT, approved_digest TEXT, published TEXT
      )
      """
    ])
  end
end

defmodule Jido.Lab.Journeys.DocumentWork.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.Journeys.DocumentWork.Record)
    resource(Jido.Lab.Journeys.DocumentWork.Import)
  end
end
