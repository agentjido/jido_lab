defmodule Jido.Lab.EveTemplates.EveCommercePlatformTemplate.Shop do
  use Jido.Agent, name: "lab_shared_shopping_line"

  alias Jido.Lab.EveTemplates.EveCommercePlatformTemplate.Payment

  @prices %{"slate notebook" => 2400, "paper clips" => 500}
  @watch_targets %{"slate notebook" => 2000, "paper clips" => 400}
  @empty_account %{cart: nil, watch: nil, checkout: nil}

  state do
    schema(
      Jido.Joi.object(%{
        accounts: Jido.Joi.map() |> Jido.Joi.default(%{}),
        refund_requests: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  routes do
    signal_source("/lab/shared-shopping-line")

    route "jido.chat.message.received" do
      action input,
        schema:
          Jido.Joi.object(%{
            "conversation_kind" => Jido.Joi.string(),
            "sender" =>
              Jido.Joi.object(%{"id" => Jido.Joi.string(), "is_bot" => Jido.Joi.boolean()}),
            "text" => Jido.Joi.string() |> Jido.Joi.nullable()
          }),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        __MODULE__.shopper_message(context, input)
      end

      state(from: output(:state))
      reply("lab.commerce.shopper_reply", from: output(:reply))
    end

    route "lab.commerce.refund_review", as: :refund_review do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        __MODULE__.review_refund(context, id)
      end

      state(from: output(:state))
      reply("lab.commerce.refund_decision", from: output(:reply))
    end
  end

  def shopper_message(%{agent_state: state, payment: payment}, data) do
    case data do
      %{
        "conversation_kind" => "direct",
        "sender" => %{"id" => owner, "is_bot" => false},
        "text" => text
      }
      when is_binary(text) ->
        account = Map.get(state.accounts, owner, @empty_account)
        act(state, account, owner, payment, text)

      _ ->
        respond(state, :unsupported_sender, "Use a direct message from a shopper account.")
    end
  end

  defp act(state, account, owner, _payment, "cart " <> product) do
    case Map.fetch(@prices, product) do
      {:ok, total} ->
        account = %{account | cart: %{product: product, total: total}, checkout: nil}
        respond(save_account(state, owner, account), :cart_saved, "Cart saved.")

      :error ->
        respond(state, :unknown_product, "Product unavailable.")
    end
  end

  defp act(state, account, owner, _payment, "watch " <> product) do
    case Map.fetch(@watch_targets, product) do
      {:ok, target} ->
        account = %{account | watch: %{product: product, target: target}}
        respond(save_account(state, owner, account), :watch_saved, "Price watch saved.")

      :error ->
        respond(state, :unknown_product, "Product unavailable.")
    end
  end

  defp act(state, account, _owner, _payment, "show") do
    cart = account.cart && "#{account.cart.product}, #{account.cart.total} cents"
    watch = account.watch && "#{account.watch.product}, #{account.watch.target} cents"
    respond(state, :shown, "Cart: #{cart || "empty"} | Watch: #{watch || "none"}")
  end

  defp act(state, %{cart: nil}, _owner, _payment, "checkout") do
    respond(state, :empty_cart, "Add an item to the cart.")
  end

  defp act(state, account, owner, _payment, "checkout") do
    checkout = Map.merge(account.cart, %{id: Jido.Id.uuid7(), owner: owner})
    account = %{account | checkout: %{terms: checkout, order_id: nil}}
    text = "Approve #{checkout.id} for #{checkout.total} cents."

    respond(save_account(state, owner, account), :checkout_ready, text, %{checkout: checkout})
  end

  defp act(state, account, owner, payment, "approve " <> id) do
    case account.checkout do
      %{terms: %{id: ^id}, order_id: order_id} when is_binary(order_id) ->
        respond(state, :checked_out, "Order #{order_id} confirmed.", %{order_id: order_id})

      %{terms: %{id: ^id} = terms} = checkout ->
        with {:ok, order} <- Payment.purchase(payment, terms) do
          account = %{account | checkout: %{checkout | order_id: order.id}}
          text = "Order #{order.id} confirmed."

          respond(save_account(state, owner, account), :checked_out, text, %{order_id: order.id})
        end

      _ ->
        respond(state, :approval_denied, "Checkout approval denied.")
    end
  end

  defp act(state, _account, owner, payment, "refund " <> order_id) do
    case Payment.refundable_order(payment, owner, order_id) do
      {:ok, order} ->
        request = %{
          id: "refund-" <> order.id,
          order_id: order.id,
          owner: owner,
          total: order.total,
          status: :pending
        }

        state = put_in(state, [:refund_requests, request.id], request)
        respond(state, :pending_refund, "Refund awaits support approval.", %{request: request})

      {:error, reason} ->
        respond(state, reason, "Refund request denied.")
    end
  end

  defp act(state, _account, _owner, _payment, _text) do
    respond(state, :unknown_command, "Choose a cart, watch, checkout, or refund command.")
  end

  def review_refund(%{agent_state: state} = context, id) do
    case Map.get(context, :reviewer_role) do
      :support -> apply_refund_review(state, context.payment, id)
      _ -> respond(state, :review_denied, "Support approval required.")
    end
  end

  defp apply_refund_review(state, payment, id) do
    case state.refund_requests[id] do
      %{status: :refunded, refund: refund} ->
        respond(state, :refunded, "Refund #{id} confirmed.", %{refund: refund})

      %{status: :pending} = request ->
        approval = Map.drop(request, [:status])

        with {:ok, refund} <- Payment.refund(payment, approval) do
          completed = Map.merge(request, %{status: :refunded, refund: refund})
          state = put_in(state, [:refund_requests, id], completed)
          respond(state, :refunded, "Refund #{id} confirmed.", %{refund: refund})
        end

      nil ->
        respond(state, :request_unavailable, "Refund request unavailable.")
    end
  end

  defp save_account(state, owner, account), do: put_in(state, [:accounts, owner], account)

  defp respond(state, status, text, fields \\ %{}) do
    {:ok, %{state: state, reply: Map.merge(fields, %{status: status, text: text})}}
  end
end
