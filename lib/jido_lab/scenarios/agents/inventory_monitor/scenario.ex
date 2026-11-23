defmodule Jido.Lab.InventoryMonitor do
  use Jido.Lab.Scenario

  alias Jido.{Agent, Signal}
  alias Jido.Lab.{Runtime, ScriptedReview}

  @threshold 10
  @alert "lab.inventory.low"
  @fixture [
    {1, %{"paper" => 12, "pens" => 2}},
    {2, %{"paper" => 9, "pens" => 2}},
    {2, %{"paper" => 9, "pens" => 2}},
    {3, %{"paper" => 7, "pens" => 1}},
    {4, %{"paper" => 10, "pens" => 1}},
    {5, %{"paper" => 6, "pens" => 1}},
    {4, %{"paper" => 10, "pens" => 1}},
    {6, %{"paper" => 5, "pens" => 1}}
  ]

  defmodule Monitor do
    use Jido.Agent, name: "lab_inventory_monitor"

    state do
      schema(
        Jido.Joi.object(%{
          revision: Jido.Joi.integer() |> Jido.Joi.default(0),
          quantities: Jido.Joi.map() |> Jido.Joi.default(%{})
        })
      )
    end

    routes do
      signal_source("/lab/inventory")

      route "lab.inventory.snapshot", as: :observe do
        action input,
          schema:
            Jido.Joi.object(%{
              revision: Jido.Joi.integer(),
              quantities: Jido.Joi.map(Jido.Joi.string(), Jido.Joi.integer())
            }),
          context: context do
          Jido.Lab.InventoryMonitor.observe(context.agent_state, input, context.alert_receiver)
        end
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "inventory-monitor",
      primary_agent: %{
        module: Jido.Lab.InventoryMonitor.Monitor,
        file: "scenario.ex",
        focus: "defmodule Monitor do"
      },
      summary: "Send one inventory alert when a product crosses below the threshold.",
      packages: ~w(jido jido_signal),
      fixture: "Versioned stock snapshots and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Compare stock and collect revisioned alerts", &prove/1}]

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

  def exercise do
    caller = self()

    Runtime.with_agent(Monitor, fn agent ->
      result =
        Enum.reduce_while(@fixture, :ok, fn {revision, quantities}, :ok ->
          signal = Monitor.observe_signal!(%{revision: revision, quantities: quantities})

          case Jido.AgentServer.call(agent, signal, context: %{alert_receiver: caller}) do
            {:ok, %{status: :committed}} -> {:cont, :ok}
            other -> {:halt, {:error, other}}
          end
        end)

      with :ok <- result do
        %{agent: %{state: current}} = Jido.AgentServer.snapshot(agent)

        {:ok,
         %{alerts: receive_alerts([]), revision: current.revision, quantities: current.quantities}}
      end
    end)
  end

  defp crossed?(prior, sku, quantity) do
    case Map.fetch(prior, sku) do
      {:ok, previous} -> previous >= @threshold and quantity < @threshold
      :error -> false
    end
  end

  defp receive_alerts(received) do
    receive do
      {:signal, %Signal{type: @alert, data: alert}} -> receive_alerts([alert | received])
    after
      0 -> Enum.reverse(received)
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that alerts match the two downward crossings and the stale snapshot adds none.",
             result,
             "Paper crossed below ten twice. Two alerts reached the recipient."
           ) do
      list =
        Enum.map_join(
          result.alerts,
          "\n",
          &"Revision #{&1.revision} | #{&1.sku} | #{&1.quantity}"
        )

      {:ok, state, [{"Received alerts", list}, {"Scripted model review", review}]}
    end
  end
end
