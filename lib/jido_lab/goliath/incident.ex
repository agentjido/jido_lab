defmodule Jido.Lab.Goliath.Incident do
  @moduledoc "Ash records for the Goliath incident review fixture."

  use Ash.Resource,
    domain: Jido.Lab.Goliath.Incidents,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido],
    notifiers: [AshJido.Notifier]

  ets do
    private?(true)
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:severity, :integer, allow_nil?: false, public?: true)

    attribute(:status, :atom,
      constraints: [one_of: [:open, :review, :closed]],
      default: :open,
      public?: true
    )

    attribute(:internal_note, :string, sensitive?: true)
    timestamps()
  end

  actions do
    defaults([:read])

    create :open do
      accept([:id, :title, :severity])
    end

    update :change_status do
      accept([:status])
    end
  end

  jido do
    action(:open, name: "goliath_open_incident")
    action(:change_status, name: "goliath_change_incident_status")
    signal_bus(:goliath_audit)

    publish(:open, "goliath.incident.opened", include: [:id, :title, :severity])

    publish(:change_status, "goliath.incident.status_changed",
      include: [:id, :status],
      metadata: [:changes]
    )
  end
end

defmodule Jido.Lab.Goliath.Incidents do
  @moduledoc "The reviewer's read interface for Goliath incident records."

  use Ash.Domain,
    otp_app: :jido_lab,
    extensions: [AshJido],
    validate_config_inclusion?: false

  resources do
    resource Jido.Lab.Goliath.Incident do
      define(:get_incident, action: :read, get_by: [:id])
    end
  end

  jido do
    expose(:get_incident, name: "goliath_get_incident", select: [:id, :title, :severity, :status])
  end
end
