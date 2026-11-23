defmodule Jido.Lab.Journeys.Support.CaseRecord do
  use Ash.Resource,
    domain: Jido.Lab.Journeys.Support.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido],
    authorizers: [Ash.Policy.Authorizer],
    notifiers: [AshJido.Notifier]

  attributes do
    uuid_primary_key(:id)
    attribute(:owner_id, :string, allow_nil?: false)
    attribute(:status_text, :string, public?: true)
    attribute(:status, :atom, default: :open, allow_nil?: false, public?: true)
    attribute(:issue_id, :integer, public?: true)
    attribute(:subject, :string, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:owner_id, :status_text, :subject])
    end

    update :escalate do
      accept([])
      change(filter(expr(status == :open)))
      change(atomic_update(:status, :eligible))
    end

    update :link do
      accept([:issue_id])
      change(filter(expr(status == :eligible and is_nil(issue_id))))
    end

    read :lookup do
      argument(:case_id, :uuid, allow_nil?: false)
      filter(expr(id == ^arg(:case_id)))
    end
  end

  policies do
    policy action(:lookup) do
      authorize_if(expr(owner_id == ^actor(:id)))
    end
  end

  jido do
    action(:lookup)
    signal_bus({Jido.Lab.Journeys.Support.GitHubFixture, :bus, []})
    publish(:escalate, "lab.case.eligible", include: [:id])
  end
end

defmodule Jido.Lab.Journeys.Support.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.Journeys.Support.CaseRecord)
  end
end
