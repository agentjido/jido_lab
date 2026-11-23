defmodule Jido.Lab.EveTemplates.EveCommercePlatformTemplate.Payment do
  @today ~D[2026-11-22]
  @old_order %{
    id: "old-order",
    owner: "42",
    product: "slate notebook",
    total: 2400,
    paid_on: ~D[2026-09-01]
  }

  def with_ledger(run) do
    {:ok, ledger} =
      Agent.start_link(fn ->
        %{orders: %{@old_order.id => @old_order}, charges: %{}, refunds: %{}, attempts: []}
      end)

    try do
      run.(ledger)
    after
      Agent.stop(ledger)
    end
  end

  def snapshot(ledger) do
    Agent.get(ledger, fn state ->
      %{state | attempts: Enum.reverse(state.attempts)}
    end)
  end

  def purchase(ledger, checkout) do
    Agent.get_and_update(ledger, fn state ->
      state = %{state | attempts: [{:charge, checkout.id} | state.attempts]}

      case Map.fetch(state.charges, checkout.id) do
        {:ok, %{approval: ^checkout, order: order}} ->
          {{:ok, order}, state}

        {:ok, _} ->
          {{:error, :checkout_conflict}, state}

        :error ->
          order = %{
            id: "order-" <> checkout.id,
            owner: checkout.owner,
            product: checkout.product,
            total: checkout.total,
            paid_on: @today
          }

          state =
            state
            |> put_in([:charges, checkout.id], %{approval: checkout, order: order})
            |> put_in([:orders, order.id], order)

          {{:ok, order}, state}
      end
    end)
  end

  def refundable_order(ledger, owner, id) do
    Agent.get(ledger, &eligible_order(&1, owner, id))
  end

  def refund(ledger, approval) do
    Agent.get_and_update(ledger, fn state ->
      state = %{state | attempts: [{:refund, approval.order_id} | state.attempts]}

      case Map.fetch(state.refunds, approval.order_id) do
        {:ok, %{approval: ^approval, refund: refund}} ->
          {{:ok, refund}, state}

        {:ok, _} ->
          {{:error, :refund_conflict}, state}

        :error ->
          case eligible_order(state, approval.owner, approval.order_id) do
            {:ok, %{total: total} = order} when total == approval.total ->
              refund = %{id: approval.id, order_id: order.id, owner: order.owner, total: total}
              state = put_in(state, [:refunds, order.id], %{approval: approval, refund: refund})
              {{:ok, refund}, state}

            {:ok, _} ->
              {{:error, :refund_total_changed}, state}

            {:error, _} = error ->
              {error, state}
          end
      end
    end)
  end

  defp eligible_order(state, owner, id) do
    with %{owner: ^owner, paid_on: paid_on} = order <- state.orders[id] do
      cond do
        Date.diff(@today, paid_on) > 30 -> {:error, :refund_period_ended}
        Map.has_key?(state.refunds, id) -> {:error, :already_refunded}
        true -> {:ok, order}
      end
    else
      _ -> {:error, :order_unavailable}
    end
  end
end
