defmodule JidoLab.Scenarios.MarketplaceListing do
  use JidoLab.Scenario,
    sources: [
      "marketplace_listing/listing.ex",
      "marketplace_listing/domain.ex",
      "../../jido_lab_web/live/listing_live.ex",
      "../../jido_lab_web/live/listing_live.html.heex",
      "../local_chat.ex"
    ]

  alias __MODULE__.Listing
  alias JidoLab.Evidence

  @impl true
  def definition do
    %{
      id: "marketplace-listing",
      packages: ~w(ash ash_jido jido jido_chat),
      chapter: "AshJido",
      fixture: "In-memory Ash records",
      check_note: "Guided checks create and verify a separate listing.",
      live_view: JidoLabWeb.ListingLive,
      group: "Ash resources",
      title: "Update an Ash listing through a Jido action",
      description: "Inspect the listing table and change its price by chat or form.",
      guide: """
      The listing lives in an in-memory **Ash ETS** table. AshJido generates a
      Jido V3 action from the resource declaration. Chat and the price form update
      the listing in the table. The guided run creates its own listing from the check inputs.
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
      {:ok, %{listing: listing, price: String.to_integer(price), original: listing.price}}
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

  def price_evidence(before, after_price) do
    %Evidence{
      summary: "The generated Jido action saved the price to Ash.",
      values: [
        {"Before (cents)", Integer.to_string(before)},
        {"After (cents)", Integer.to_string(after_price)}
      ],
      source: %{file: "marketplace_listing.ex", focus: "Jido.Exec.run(Listing.Jido.UpdatePrice"}
    }
  end

  defp update_price(state) do
    with {:ok, listing} <- change_price(state.listing.id, state.price) do
      {:ok, %{state | listing: listing}, price_evidence(state.listing.price, listing.price)}
    end
  end

  defp read_listing(state, expected) do
    with {:ok, listing} <- fetch_listing(state.listing.id) do
      if is_nil(expected) or listing.price == expected do
        {:ok, %{state | listing: listing},
         %Evidence{
           summary: "Ash returned the stored record.",
           values: [
             {"Listing", listing.title},
             {"Original price in cents", Integer.to_string(state.original)},
             {"Stored price in cents", Integer.to_string(listing.price)}
           ],
           source: %{file: "marketplace_listing.ex", focus: "defp read_listing"}
         }}
      else
        {:error, {:unexpected_price, listing.price}}
      end
    end
  end
end
