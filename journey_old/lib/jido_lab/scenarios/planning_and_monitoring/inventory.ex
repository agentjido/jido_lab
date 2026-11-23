defmodule Jido.Lab.Journeys.PlanningAndMonitoring.Inventory do
  alias Jido.{Agent, Signal}

  @threshold 10
  @alert "lab.inventory.low"

  def observe(%{revision: old} = state, %{revision: revision}, _receiver) when revision <= old,
    do: {:ok, state}

  def observe(state, %{revision: revision, quantities: quantities}, receiver) do
    alerts =
      for {sku, quantity} <- Enum.sort(quantities),
          crossed?(state.quantities, sku, quantity) do
        signal =
          Signal.new!(@alert, %{sku: sku, quantity: quantity, revision: revision},
            source: "/lab/inventory"
          )

        Agent.Directive.emit(signal, {:pid, target: receiver, delivery_mode: :async})
      end

    {:ok, %{state | revision: revision, quantities: quantities}, alerts}
  end

  defp crossed?(prior, sku, quantity) do
    case Map.fetch(prior, sku) do
      {:ok, previous} -> previous >= @threshold and quantity < @threshold
      :error -> false
    end
  end
end
