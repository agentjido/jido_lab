defmodule JidoLab.Scenarios.MarketplaceListing do
  use JidoLab.Scenario,
    sources: ["../../jido_lab_web/live/listing_live.ex", "../local_chat.ex", "../inference.ex"]

  defmodule Listing do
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

  defmodule Domain do
    use Ash.Domain, otp_app: :jido_lab

    resources do
      resource(Listing)
    end
  end

  @impl true
  def definition do
    %{
      id: "marketplace-listing",
      chapter: "AshJido",
      live_view: JidoLabWeb.ListingLive,
      group: "Ash resources",
      title: "Update an Ash listing through a Jido action",
      description: "Inspect the listing table and change its price by chat or form.",
      guide: """
      The listing lives in an in-memory **Ash ETS** table. AshJido generates a
      Jido V3 action from the resource declaration. Chat and the price form update
      the listing in the table. The guided run creates its own listing from the sidebar inputs.
      """,
      fields: [
        %{id: "title", label: "Listing title", default: "Vintage camera"},
        %{
          id: "price",
          label: "New price in cents",
          default: "2500",
          choices: ["2500", "5000", "10000"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"title" => title, "price" => price}) do
    with {:ok, listing} <- create_listing(title) do
      {:ok, %{listing: listing, price: String.to_integer(price)}}
    end
  end

  @impl true
  def steps do
    [
      {"Read the original listing", &read_listing(&1, 1000)},
      {"Run the price action", &update_price/1},
      {"Verify the stored price", &read_listing(&1, &1.price)}
    ]
  end

  @impl true
  def commands, do: [{"read", "Read the listing", &read_listing(&1, nil)}]

  @impl true
  def close(state), do: Ash.destroy(state.listing)

  def create_listing(title),
    do: Ash.create(Listing, %{title: title, price: 1000}, action: :create)

  def fetch_listing(id), do: Ash.get(Listing, id)

  def change_price(id, price) do
    case Jido.Exec.run(Listing.Jido.UpdatePrice, %{id: id, price: price}, %{}, max_attempts: 1) do
      {:ok, %{result: %{price: ^price}}} -> fetch_listing(id)
      result -> {:error, {:unexpected_action_result, result}}
    end
  end

  defp update_price(state) do
    with {:ok, listing} <- change_price(state.listing.id, state.price) do
      {:ok, %{state | listing: listing}, [{"Action result", Integer.to_string(listing.price)}]}
    end
  end

  defp read_listing(state, expected) do
    with {:ok, listing} <- fetch_listing(state.listing.id) do
      if is_nil(expected) or listing.price == expected do
        {:ok, %{state | listing: listing},
         [{"Listing", listing.title}, {"Stored price in cents", Integer.to_string(listing.price)}]}
      else
        {:error, {:unexpected_price, listing.price}}
      end
    end
  end
end
