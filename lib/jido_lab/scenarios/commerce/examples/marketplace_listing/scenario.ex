defmodule Jido.Lab.MarketplaceListing do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../listing_rules.ex",
      "../../listing.ex",
      "../../domain.ex",
      "../../../../local_chat.ex"
    ]

  alias Jido.Lab.Journeys.Commerce.Agent

  alias __MODULE__.Listing
  alias Jido.Lab.{Evidence, Runtime}

  @impl true
  def definition do
    %{
      id: "marketplace-listing",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.listing.change_price")
      },
      packages: ~w(ash ash_jido jido jido_chat),
      fixture: "In-memory Ash records",
      check_note: "Guided checks create and verify a separate listing.",
      live_view: Jido.Lab.Web.ListingLive,
      summary: "Inspect the listing table and change its price by chat or form.",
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
    signal = Agent.change_price_signal!(%{price: price})

    with {:ok, %{result: :updated}} <- call(id, signal),
         {:ok, listing} <- fetch_listing(id) do
      {:ok, listing, signal.type}
    end
  end

  def call(id, signal) do
    Runtime.with_agent(Agent, fn agent ->
      Runtime.call(agent, signal, context: %{listing_id: id})
    end)
  end

  def price_evidence(before, after_price, signal_type) do
    %Evidence{
      summary: "The generated Jido action saved the price to Ash.",
      values: [
        {"Input signal", signal_type},
        {"Before (cents)", Integer.to_string(before)},
        {"After (cents)", Integer.to_string(after_price)}
      ],
      source: %{file: "listing_rules.ex", focus: "Jido.Exec.run(Listing.Jido.UpdatePrice"}
    }
  end

  defp update_price(state) do
    with {:ok, listing, signal_type} <- change_price(state.listing.id, state.price) do
      {:ok, %{state | listing: listing},
       price_evidence(state.listing.price, listing.price, signal_type)}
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
           source: %{file: "scenario.ex", focus: "defp read_listing"}
         }}
      else
        {:error, {:unexpected_price, listing.price}}
      end
    end
  end
end
