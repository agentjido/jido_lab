defmodule Jido.Lab.Journeys.Commerce.Agent do
  use Jido.Agent, name: "lab_commerce"

  alias Jido.Lab.Journeys.Commerce.{Demand, ListingRules, Shopping}
  alias Jido.Agent.Directive

  state do
    schema(
      Jido.Joi.object(%{
        score: Jido.Joi.integer() |> Jido.Joi.default(50),
        accounts: Jido.Joi.map() |> Jido.Joi.default(%{}),
        refund_requests: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  routes do
    signal_source("/lab/commerce")

    route "lab.listing.change_price", as: :change_price do
      action %{price: price},
        schema: Jido.Joi.object(%{price: Jido.Joi.integer()}),
        context: context do
        ListingRules.change_price(context.listing_id, price)
      end

      state(:unchanged)
      reply("lab.listing.price_changed", from: output())
    end

    route "jido.chat.message.received" do
      action message,
        schema:
          Jido.Joi.union([
            Jido.Joi.object(%{
              "conversation_kind" => Jido.Joi.string(),
              "sender" =>
                Jido.Joi.object(%{"id" => Jido.Joi.string(), "is_bot" => Jido.Joi.boolean()}),
              "text" => Jido.Joi.string() |> Jido.Joi.nullable()
            }),
            Jido.Joi.object(%{"text" => Jido.Joi.string()})
          ]),
        context: context do
        handle_chat(message, context)
      end
    end

    route "lab.commerce.refund_review", as: :refund_review do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        Shopping.review_refund(context, id)
      end

      state(from: output(:state))
      reply("lab.commerce.refund_decision", from: output(:reply))
    end

    route "lab.demand.adjust", Demand, as: :adjust do
      state(from: output())
    end
  end

  defp handle_chat(%{"text" => text}, %{listing_id: id} = context) when is_binary(text) do
    with {:ok, data} <- ListingRules.handle_message(id, text),
         {:ok, reply} <- Jido.Agent.build_signal(context, "lab.listing.message_handled", data) do
      {:ok, context.agent_state, [Directive.reply(reply)]}
    end
  end

  defp handle_chat(message, %{payment: _} = context) do
    with {:ok, %{state: state, reply: data}} <- Shopping.shopper_message(context, message),
         {:ok, reply} <- Jido.Agent.build_signal(context, "lab.commerce.shopper_reply", data) do
      {:ok, state, [Directive.reply(reply)]}
    end
  end

  defp handle_chat(_message, _context), do: {:error, :unknown_commerce_context}
end
