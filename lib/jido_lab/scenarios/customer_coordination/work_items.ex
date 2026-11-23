defmodule Jido.Lab.FolioTriage.Project do
  use Ash.Resource, domain: Jido.Lab.FolioTriage.Domain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:title]])
  end

  relationships do
    has_many(:items, Jido.Lab.FolioTriage.Item)
  end
end

defmodule Jido.Lab.FolioTriage.Item do
  use Ash.Resource,
    domain: Jido.Lab.FolioTriage.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
  end

  relationships do
    belongs_to(:project, Jido.Lab.FolioTriage.Project, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:title]])

    update :triage do
      argument(:project_id, :uuid, allow_nil?: false)
      change(set_attribute(:project_id, arg(:project_id)))
    end
  end

  jido do
    action(:triage)
  end
end

defmodule Jido.Lab.FolioTriage.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.FolioTriage.Project)
    resource(Jido.Lab.FolioTriage.Item)
  end
end
