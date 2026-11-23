defmodule Jido.Lab.TelegramCaseLookup.CaseRecord do
  use Ash.Resource,
    domain: Jido.Lab.TelegramCaseLookup.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido],
    authorizers: [Ash.Policy.Authorizer]

  attributes do
    uuid_primary_key(:id)
    attribute(:owner_id, :string, allow_nil?: false)
    attribute(:status, :string, allow_nil?: false, public?: true)
    attribute(:subject, :string, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:destroy])

    create :create do
      primary?(true)
      accept([:owner_id, :status, :subject])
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
  end
end

defmodule Jido.Lab.TelegramCaseLookup.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.TelegramCaseLookup.CaseRecord)
  end
end
