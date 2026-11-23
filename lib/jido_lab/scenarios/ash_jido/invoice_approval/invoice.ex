defmodule Jido.Lab.InvoiceApproval.Invoice do
  use Ash.Resource,
    domain: Jido.Lab.InvoiceApproval.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  attributes do
    uuid_primary_key(:id)
    attribute(:owner_id, :string, default: "northstar", allow_nil?: false)
    attribute(:total, :integer, public?: true, allow_nil?: false)
    attribute(:order_total, :integer, public?: true, allow_nil?: false)
    attribute(:revision, :integer, default: 1, public?: true, allow_nil?: false)
    attribute(:bill_id, :uuid, public?: true)
    attribute(:bill_total, :integer, public?: true)
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:owner_id, :total, :order_total])
    end

    update :correct do
      accept([:total])
      change(filter(expr(is_nil(bill_id))))
      change(atomic_update(:revision, expr(revision + 1)))
    end

    update :approve do
      accept([])
      argument(:reviewed_revision, :integer, allow_nil?: false)

      change(
        filter(
          expr(
            revision == ^arg(:reviewed_revision) and is_nil(bill_id) and total == order_total and
              owner_id == ^actor(:id)
          )
        )
      )

      change(atomic_update(:bill_id, expr(id)))
      change(atomic_update(:bill_total, expr(total)))
      change(atomic_update(:revision, expr(revision + 1)))
    end
  end

  jido do
    action(:approve)
  end
end

defmodule Jido.Lab.InvoiceApproval.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.InvoiceApproval.Invoice)
  end
end
