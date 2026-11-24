defmodule Jido.Lab.Journeys.TeamCommunication.Grant do
  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.TeamCommunication.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("conversation_grants")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, public?: true, allow_nil?: false)
    attribute(:active, :boolean, public?: true, allow_nil?: false)
  end

  actions do
    defaults([:read, create: [:id, :active], update: [:active]])
  end

  def start(id, file) do
    SQLite.start(id, file, [
      """
      CREATE TABLE conversation_grants (
        id TEXT PRIMARY KEY NOT NULL, active INTEGER NOT NULL
      )
      """
    ])
  end
end

defmodule Jido.Lab.Journeys.TeamCommunication.Domain do
  use Ash.Domain, otp_app: :jido_lab, extensions: [AshJido]

  resources do
    resource Jido.Lab.Journeys.TeamCommunication.Grant do
      define(:get_grant, action: :read, get_by: [:id])
    end
  end

  jido do
    expose(:get_grant)
  end
end
