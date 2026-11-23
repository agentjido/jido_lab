defmodule Jido.Lab.TelegramFileIntake.Import do
  use Ash.Resource,
    domain: Jido.Lab.TelegramFileIntake.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:account, :string, allow_nil?: false, public?: true)
    attribute(:room, :string, allow_nil?: false, public?: true)
    attribute(:sender, :string, allow_nil?: false, public?: true)
    attribute(:file_ref, :string, allow_nil?: false, public?: true)
    attribute(:path, :string, allow_nil?: false, public?: true)
    attribute(:digest, :string, public?: true)
    attribute(:completed, :boolean, default: false, allow_nil?: false, public?: true)
    attribute(:receipt_id, :string, public?: true)
  end

  jido do
    action(:reserve)
    action(:prepare)
    action(:complete)
    action(:save_receipt)
    action(:lookup_status)
  end

  actions do
    defaults([:read, :destroy])

    create :reserve do
      accept([:id, :account, :room, :sender, :file_ref, :path])
      validate(attribute_equals(:sender, "42"))
    end

    read :lookup_status do
      argument(:import_id, :string, allow_nil?: false)
      argument(:account_id, :string, allow_nil?: false)
      argument(:room_id, :string, allow_nil?: false)
      argument(:sender_id, :string, allow_nil?: false)

      filter(
        expr(
          id == ^arg(:import_id) and account == ^arg(:account_id) and room == ^arg(:room_id) and
            sender == ^arg(:sender_id)
        )
      )
    end

    update :prepare do
      accept([:digest])
      require_attributes([:digest])
    end

    update :complete do
      accept([])
      change(set_attribute(:completed, true))
    end

    update :save_receipt do
      accept([:receipt_id])
      require_attributes([:receipt_id])
    end
  end
end

defmodule Jido.Lab.TelegramFileIntake.Domain do
  use Ash.Domain, otp_app: :jido_lab

  resources do
    resource(Jido.Lab.TelegramFileIntake.Import)
  end
end
