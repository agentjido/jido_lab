defmodule Jido.Lab.AshCaseIssue.Record do
  use Ash.Resource,
    domain: Jido.Lab.AshCaseIssue.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido],
    notifiers: [AshJido.Notifier]

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true, allow_nil?: false)
    attribute(:status, :atom, default: :open, public?: true, allow_nil?: false)
    attribute(:issue_id, :integer, public?: true)
  end

  actions do
    defaults([:read, :destroy])

    create :open do
      accept([:title])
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
  end

  jido do
    signal_bus({Jido.Lab.AshCaseIssue.Fixture, :bus, []})
    publish(:escalate, "lab.case.eligible", include: [:id])
  end
end

defmodule Jido.Lab.AshCaseIssue.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.AshCaseIssue.Record)
  end
end
