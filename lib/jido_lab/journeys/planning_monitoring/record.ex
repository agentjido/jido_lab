defmodule Jido.Lab.Journeys.PlanningMonitoring.Request do
  alias Jido.Lab.{LoomStore, SQLite}
  alias Jido.Lab.Journeys.PlanningMonitoring.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("booking_requests")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:room, :string, public?: true, allow_nil?: false)
    attribute(:slot, :integer, public?: true, allow_nil?: false)
    attribute(:run, :string, public?: true, allow_nil?: false)
    attribute(:revision, :integer, public?: true, default: 1)
    attribute(:status, :string, public?: true, default: "waiting")
    attribute(:event, :string, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [:id, :room, :slot, :run],
      update: [:slot, :revision, :status, :event]
    ])
  end

  def start(id, file) do
    SQLite.start(id, file, [
      LoomStore.table(),
      """
      CREATE TABLE booking_requests (
        id TEXT PRIMARY KEY NOT NULL, room TEXT NOT NULL, slot INTEGER NOT NULL,
        run TEXT NOT NULL, revision INTEGER NOT NULL, status TEXT NOT NULL, event TEXT
      )
      """,
      """
      CREATE TABLE reservations (
        slot INTEGER PRIMARY KEY NOT NULL, request TEXT UNIQUE NOT NULL
      )
      """
    ])
  end
end

defmodule Jido.Lab.Journeys.PlanningMonitoring.Reservation do
  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.PlanningMonitoring.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(SQLite.Repo)
    table("reservations")
  end

  attributes do
    attribute(:slot, :integer, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:request, :string, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: [:slot, :request]])
  end
end

defmodule Jido.Lab.Journeys.PlanningMonitoring.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.Journeys.PlanningMonitoring.Request)
    resource(Jido.Lab.Journeys.PlanningMonitoring.Reservation)
  end
end
