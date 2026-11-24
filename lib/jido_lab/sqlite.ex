defmodule Jido.Lab.SQLite.Repo do
  use AshSqlite.Repo, otp_app: :jido_lab

  @impl true
  def min_sqlite_version, do: Version.parse!("3.35.0")
end

defmodule Jido.Lab.SQLite do
  @moduledoc "Starts an isolated SQLite repository for a Lab run."

  alias Jido.Lab.SQLite.Repo

  def name(id), do: {:global, {Repo, id}}

  def start(id, database, schema) do
    with {:ok, repo} <- Repo.start_link(name: name(id), database: database, pool_size: 1) do
      try do
        in_run(id, fn ->
          Enum.each(schema, &Repo.query!/1)
        end)

        {:ok, repo}
      rescue
        error ->
          Supervisor.stop(repo)
          {:error, error}
      end
    end
  end

  def in_run(id, operation) do
    previous =
      Repo.put_dynamic_repo(GenServer.whereis(name(id)) || raise("Missing Lab database"))

    try do
      operation.()
    after
      Repo.put_dynamic_repo(previous)
    end
  end
end
