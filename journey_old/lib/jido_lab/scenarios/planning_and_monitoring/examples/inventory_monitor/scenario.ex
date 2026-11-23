defmodule Jido.Lab.InventoryMonitor do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../inventory.ex"]

  alias Jido.Lab.DurableGoalsCoach.Agent

  alias Jido.Signal
  alias Jido.Lab.{Runtime, ScriptedReview}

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

  @impl true
  def definition do
    %{
      id: "inventory-monitor",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.inventory.snapshot")},
      summary: "Send one inventory alert when a product crosses below the threshold.",
      packages: ~w(jido jido_signal),
      fixture: "Versioned stock snapshots and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Compare stock and collect revisioned alerts", &prove/1}]

  def exercise do
    caller = self()

    Runtime.with_agent(Agent, fn agent ->
      result =
        Enum.reduce_while(@fixture, :ok, fn {revision, quantities}, :ok ->
          signal = Agent.observe_signal!(%{revision: revision, quantities: quantities})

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
