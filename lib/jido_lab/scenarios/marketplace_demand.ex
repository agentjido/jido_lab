defmodule JidoLab.Scenarios.MarketplaceDemand do
  use JidoLab.Scenario

  defmodule Tracker do
    use Jido.Agent, name: "lab_demand_tracker"

    state do
      schema(Jido.Joi.object(%{score: Jido.Joi.integer() |> Jido.Joi.default(50)}))
    end

    routes do
      signal_source("/jido-lab/demand")
      route("lab.demand.adjust", __MODULE__.Adjust, as: :adjust)
    end

    defmodule Adjust do
      use Jido.Action,
        name: "lab_demand_adjust",
        schema: Jido.Joi.object(%{delta: Jido.Joi.integer()})

      @impl true
      def run(%{delta: delta}, %{agent_state: state}) do
        {:ok, %{score: max(state.score + delta, 0)}}
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "marketplace-demand",
      packages: ~w(jido jido_action),
      chapter: "Marketplace",
      group: "Agent state",
      title: "Boost, cool, and decay a demand score",
      description: "Send three Jido V3 signals and inspect the running demand score.",
      fields: [%{id: "boost", label: "Boost", default: "10", choices: ["5", "10", "20"]}]
    }
  end

  @impl true
  def setup(%{"boost" => boost}) do
    {:ok, %{agent: Tracker.instantiate!(id: "lab-demand"), boost: String.to_integer(boost)}}
  end

  @impl true
  def steps do
    [
      {"Boost demand", &adjust(&1, &1.boost, 50 + &1.boost)},
      {"Cool demand", &adjust(&1, -5, 45 + &1.boost)},
      {"Apply one manual decay tick", &adjust(&1, -2, 43 + &1.boost)}
    ]
  end

  @impl true
  def commands, do: [{"score", "Inspect demand", &show_score/1}]

  @impl true
  def close(_state), do: :ok

  defp adjust(state, delta, expected) do
    case Tracker.cmd(state.agent, Tracker.adjust_signal!(%{delta: delta})) do
      {:ok, %{state: %{score: ^expected}} = agent, []} -> show_score(%{state | agent: agent})
      result -> {:error, {:unexpected_demand, result}}
    end
  end

  defp show_score(state), do: {:ok, state, [{"Demand score", to_string(state.agent.state.score)}]}
end
