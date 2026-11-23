defmodule Jido.Lab.RecoverCodingJob.Job do
  use Ash.Resource,
    domain: Jido.Lab.RecoverCodingJob.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  attributes do
    uuid_primary_key(:id)
    attribute(:input_revision, :string, public?: true, allow_nil?: false)
    attribute(:artifact, :string, public?: true)
    attribute(:artifact_digest, :string, public?: true)

    attribute(:status, :atom,
      default: :approved,
      constraints: [one_of: [:approved, :staged, :accepted]],
      public?: true,
      allow_nil?: false
    )
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:input_revision])
    end

    update :stage do
      accept([:artifact, :artifact_digest])
      require_attributes([:artifact, :artifact_digest])
      change(filter(expr(status == :approved)))
      change(set_attribute(:status, :staged))
    end

    update :accept do
      accept([])
      argument(:reviewed_revision, :string, allow_nil?: false)
      argument(:reviewed_digest, :string, allow_nil?: false)

      change(
        filter(
          expr(
            status == :staged and input_revision == ^arg(:reviewed_revision) and
              artifact_digest == ^arg(:reviewed_digest)
          )
        )
      )

      change(set_attribute(:status, :accepted))
    end
  end

  jido do
    action(:stage)
    action(:accept)
  end
end

defmodule Jido.Lab.RecoverCodingJob.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.RecoverCodingJob.Job)
  end
end
