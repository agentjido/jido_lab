defmodule Jido.Lab.MarketplaceListing.Agent do
  use Jido.Agent, name: "lab_marketplace_listing"

  alias Jido.Lab.MarketplaceListing.Listing

  @max_price 10_000_000

  def max_price, do: @max_price

  routes do
    signal_source("/lab/marketplace-listing")

    route "lab.listing.change_price", as: :change_price do
      action %{price: price},
        schema: Jido.Joi.object(%{price: Jido.Joi.integer()}),
        context: context do
        change_price(context.listing_id, price)
      end

      state(:unchanged)
      reply("lab.listing.price_changed", from: output())
    end

    route "jido.chat.message.received" do
      action %{"text" => text},
        schema: Jido.Joi.object(%{"text" => Jido.Joi.string()}),
        context: context do
        handle_message(context.listing_id, text)
      end

      state(:unchanged)
      reply("lab.listing.message_handled", from: output())
    end
  end

  defp handle_message(id, text) do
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

  defp change_price(id, price) when price in 1..@max_price do
    case Jido.Exec.run(Listing.Jido.UpdatePrice, %{id: id, price: price}, %{}, max_attempts: 1) do
      {:ok, %{result: %{price: ^price}}} -> {:ok, %{result: :updated}}
      result -> {:error, {:unexpected_action_result, result}}
    end
  end

  defp change_price(_id, _price), do: {:error, :invalid_price}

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
