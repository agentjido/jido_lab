defmodule Jido.Lab.LoomStore do
  @moduledoc "Supplies the private Ash table used by Loom in an isolated Lab database."

  def table do
    """
    CREATE TABLE IF NOT EXISTS loom_records (
      key BLOB PRIMARY KEY NOT NULL, value BLOB NOT NULL, write_token BLOB NOT NULL
    )
    """
  end
end

defmodule Jido.Lab.LoomStore.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.LoomStore.Record)
  end
end

defmodule Jido.Lab.LoomStore.Record do
  alias Jido.Lab.LoomStore.Domain
  alias Jido.Lab.SQLite.Repo

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer, extensions: [AshJido]

  sqlite do
    repo(Repo)
    table("loom_records")
  end

  jido do
    persistence_store()
  end
end
