defmodule Jido.Lab.CustomerOnboardingAssistant.Record do
  use Ash.Resource,
    domain: Jido.Lab.CustomerOnboardingAssistant.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  attributes do
    uuid_primary_key(:id)
    attribute(:revision, :integer, default: 0, allow_nil?: false)
    attribute(:source_revision, :string)
    attribute(:draft_id, :string)
    attribute(:checklist, :string)
    attribute(:approved_revision, :integer)
  end

  actions do
    defaults([:create, :read, :destroy])

    update :stage do
      accept([:source_revision, :draft_id, :checklist])
      change(filter(expr(is_nil(approved_revision))))
      change(atomic_update(:revision, expr(revision + 1)))
    end

    update :approve do
      accept([])
      argument(:expected_revision, :integer, allow_nil?: false)
      change(filter(expr(revision == ^arg(:expected_revision) and is_nil(approved_revision))))
      change(atomic_update(:approved_revision, expr(revision)))
    end
  end

  jido do
    action(:approve)
  end
end

defmodule Jido.Lab.CustomerOnboardingAssistant.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.CustomerOnboardingAssistant.Record)
  end
end
