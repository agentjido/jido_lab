defmodule Jido.Lab.Journeys.SupportOperations.CaseRecord do
  @moduledoc "Owns case visibility and stores the issue link."

  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.SupportOperations.Domain

  use Ash.Resource,
    domain: Domain,
    data_layer: AshSqlite.DataLayer,
    extensions: [AshJido],
    authorizers: [Ash.Policy.Authorizer]

  sqlite do
    repo(SQLite.Repo)
    table("support_cases")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:owner, :string, allow_nil?: false, public?: true)
    attribute(:subject, :string, allow_nil?: false, public?: true)
    attribute(:revision, :integer, public?: true, default: 1)
    attribute(:approval_required, :boolean, allow_nil?: false, public?: true, default: true)
    attribute(:evidence, :string, public?: true)
    attribute(:requested_by, :string, public?: true)
    attribute(:issue, :integer, public?: true)
    attribute(:issue_repo, :string, public?: true)
    attribute(:issue_connection, :string, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [:id, :owner, :subject, :approval_required],
      update: [
        :owner,
        :revision,
        :evidence,
        :requested_by,
        :issue,
        :issue_repo,
        :issue_connection
      ]
    ])

    read :lookup do
      argument(:case_id, :string, allow_nil?: false)
      filter(expr(id == ^arg(:case_id)))
    end
  end

  policies do
    policy action(:lookup) do
      authorize_if(expr(owner == ^actor(:id)))
    end
  end

  jido do
    action(:lookup)
  end

  def start(id, database) do
    SQLite.start(id, database, [
      """
      CREATE TABLE support_cases (
        id TEXT PRIMARY KEY NOT NULL, owner TEXT NOT NULL, subject TEXT NOT NULL,
        revision INTEGER NOT NULL, approval_required INTEGER NOT NULL,
        evidence TEXT, requested_by TEXT, issue INTEGER, issue_repo TEXT, issue_connection TEXT
      )
      """
    ])
  end
end

defmodule Jido.Lab.Journeys.SupportOperations.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.Journeys.SupportOperations.CaseRecord)
  end
end
