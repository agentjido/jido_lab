defmodule JidoLab.Scenarios.MarketplaceListing.Listing do
  use Ash.Resource,
    domain: JidoLab.Scenarios.MarketplaceListing.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:price, :integer, allow_nil?: false, public?: true)
  end

  jido do
    action(:update_price)
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      accept([:title, :price])
    end

    update :update_price do
      argument(:price, :integer, allow_nil?: false)
      change(set_attribute(:price, arg(:price)))
    end
  end
end
