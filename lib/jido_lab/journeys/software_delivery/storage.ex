defmodule Jido.Lab.Journeys.SoftwareDelivery.Storage do
  @moduledoc "Defines the Ash job and Loom tables for a factory run."

  alias Jido.Lab.SQLite

  @schema [
    """
    CREATE TABLE IF NOT EXISTS factory_jobs (
      id TEXT PRIMARY KEY NOT NULL, delivery_id TEXT NOT NULL,
      room_id TEXT, message_id TEXT, run_id TEXT NOT NULL,
      candidate TEXT, check_id TEXT, review_id TEXT, approved_commit TEXT, draft INTEGER, chat_receipt TEXT,
      artifact TEXT, base TEXT, harness_run TEXT,
      harness_session TEXT, harness_edit_turn TEXT, harness_review_turn TEXT, draft_title TEXT, draft_request TEXT
    )
    """
  ]

  def start(id, database), do: SQLite.start(id, database, [Jido.Lab.LoomStore.table() | @schema])
  defdelegate name(id), to: SQLite
  defdelegate in_run(id, operation), to: SQLite
end

defmodule Jido.Lab.Journeys.SoftwareDelivery.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.Journeys.SoftwareDelivery.Job)
  end
end

defmodule Jido.Lab.Journeys.SoftwareDelivery.Job do
  alias Jido.Lab.Journeys.SoftwareDelivery.Domain
  alias Jido.Lab.SQLite.Repo

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(Repo)
    table("factory_jobs")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:delivery_id, :string, allow_nil?: false, public?: true)
    attribute(:room_id, :string, public?: true)
    attribute(:message_id, :string, public?: true)
    attribute(:run_id, :string, allow_nil?: false, public?: true)
    attribute(:artifact, :string, public?: true)
    attribute(:base, :string, public?: true)
    attribute(:harness_run, :string, public?: true)
    attribute(:harness_session, :string, public?: true)
    attribute(:harness_edit_turn, :string, public?: true)
    attribute(:harness_review_turn, :string, public?: true)
    attribute(:candidate, :string, public?: true)
    attribute(:check_id, :string, public?: true)
    attribute(:review_id, :string, public?: true)
    attribute(:approved_commit, :string, public?: true)
    attribute(:draft, :integer, public?: true)
    attribute(:chat_receipt, :string, public?: true)
    attribute(:draft_title, :string, public?: true)
    attribute(:draft_request, :string, public?: true)
  end

  actions do
    defaults([:read, create: [:id, :delivery_id, :room_id, :message_id, :run_id]])

    create :save_worker_result do
      accept([
        :id,
        :delivery_id,
        :run_id,
        :artifact,
        :base,
        :harness_session,
        :harness_edit_turn,
        :harness_review_turn
      ])
    end

    update :accept_worker_result do
      accept([:candidate, :check_id, :review_id, :approved_commit])
    end

    update :record_candidate do
      accept([:candidate, :check_id, :review_id, :harness_run, :draft_title, :draft_request])
      require_atomic?(false)
    end

    update :record_approval do
      accept([:approved_commit])
      require_atomic?(false)
    end

    update :record_chat_receipt do
      accept([:chat_receipt])
      require_atomic?(false)
    end

    update :record_draft do
      accept([:draft])
      require_atomic?(false)
    end
  end
end
