defmodule Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Job do
  use Ash.Resource,
    domain: Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  attributes do
    uuid_primary_key(:id, writable?: true)
    attribute(:issue_id, :integer, public?: true, allow_nil?: false)
    attribute(:base, :string, public?: true, allow_nil?: false)
    attribute(:status, :atom, default: :pending, public?: true, allow_nil?: false)
    attribute(:candidate, :string, public?: true)
    attribute(:reviewed, :string, public?: true)
    attribute(:test_commit, :string, public?: true)
    attribute(:draft_pr, :integer, public?: true)
    attribute(:rounds, :integer, default: 0, public?: true)
  end

  actions do
    defaults([:read, :destroy])

    create :issue do
      accept([:id, :issue_id, :base])
    end

    update :approve do
      accept([])
      change(filter(expr(status == :pending)))
      change(atomic_update(:status, :approved))
    end

    update :reject_plan do
      accept([])
      change(filter(expr(status == :pending)))
      change(atomic_update(:status, :plan_rejected))
    end

    update :stage do
      accept([:candidate])
      change(filter(expr(status in [:approved, :revision_requested])))
      change(atomic_update(:status, :staged))
    end

    update :reject_patch do
      accept([])
      change(filter(expr(status == :staged)))
      change(atomic_update(:status, :revision_requested))
      change(atomic_update(:rounds, expr(rounds + 1)))
    end

    update :accept_patch do
      accept([])
      change(filter(expr(status == :staged)))
      change(atomic_update(:status, :reviewed))
      change(atomic_update(:reviewed, expr(candidate)))
      change(atomic_update(:test_commit, expr(candidate)))
      change(atomic_update(:rounds, expr(rounds + 1)))
    end

    update :publish do
      accept([:draft_pr])
      change(filter(expr(status == :reviewed and is_nil(draft_pr))))
      change(atomic_update(:status, :published))
    end
  end

  jido do
    action(:approve)
  end
end

defmodule Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Job)
  end
end
