defmodule Jido.Lab.IndependentPatchAcceptance.Verdict do
  use Ash.Resource,
    domain: Jido.Lab.IndependentPatchAcceptance.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  attributes do
    uuid_primary_key(:id)
    attribute(:commit_sha, :string, public?: true, allow_nil?: false)
    attribute(:accepted, :boolean, public?: true, allow_nil?: false)
  end

  actions do
    defaults([:read, :destroy])
    create(:record, primary?: true, accept: [:commit_sha, :accepted])
  end

  jido do
    action(:record)
  end
end

defmodule Jido.Lab.IndependentPatchAcceptance.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.IndependentPatchAcceptance.Verdict)
  end
end
