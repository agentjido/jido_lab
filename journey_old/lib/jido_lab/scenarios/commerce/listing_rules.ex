defmodule Jido.Lab.Journeys.Commerce.ListingRules do
  alias Jido.Lab.MarketplaceListing.Listing

  @max_price 10_000_000

  def max_price, do: @max_price

  def handle_message(id, text) do
    normalized = String.downcase(text)

    case Regex.run(~r/^(?:set|update|change)(?: the)? price(?: to)? (.+?)[.!?]?$/, normalized) do
      [_, amount] ->
        case parse_amount(amount) do
          {:ok, price} -> change_price(id, price)
          :error -> {:ok, %{result: :invalid_price}}
        end

      nil ->
        {:ok,
         %{result: :question, show_price: Regex.match?(~r/\b(price|listing|show)\b/, normalized)}}
    end
  end

  def change_price(id, price) when price in 1..@max_price do
    case Jido.Exec.run(Listing.Jido.UpdatePrice, %{id: id, price: price}, %{}, max_attempts: 1) do
      {:ok, %{result: %{price: ^price}}} -> {:ok, %{result: :updated}}
      result -> {:error, {:unexpected_action_result, result}}
    end
  end

  def change_price(_id, _price), do: {:error, :invalid_price}

  defp parse_amount("$" <> amount) do
    case Regex.run(~r/^(\d{1,6})(?:\.(\d{1,2}))?$/, amount) do
      [_, dollars] ->
        parse_cents(Integer.to_string(String.to_integer(dollars) * 100))

      [_, dollars, cents] ->
        value =
          String.to_integer(dollars) * 100 + String.to_integer(String.pad_trailing(cents, 2, "0"))

        parse_cents(Integer.to_string(value))

      _ ->
        :error
    end
  end

  defp parse_amount(amount), do: amount |> String.replace_suffix(" cents", "") |> parse_cents()

  def parse_cents(text) do
    case Integer.parse(text) do
      {price, ""} when price in 1..@max_price -> {:ok, price}
      _ -> :error
    end
  end
end
