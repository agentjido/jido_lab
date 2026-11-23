defmodule Jido.Lab.MarketplaceDemand do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../demand.ex"]

  alias Jido.Lab.Journeys.Commerce.Agent

  alias Jido.AgentServer
  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "marketplace-demand",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.demand.adjust")},
      packages: ~w(jido jido_action),
      summary: "Send three Jido V3 signals and inspect the running demand score.",
      fields: [%{id: "boost", label: "Boost", default: "10", choices: ["5", "10", "20"]}]
    }
  end

  @impl true
  def setup(%{"boost" => boost}) do
    with {:ok, agent} <- Runtime.start_agent(Agent) do
      {:ok, %{agent: agent, boost: String.to_integer(boost)}}
    end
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
  def close(%{agent: agent}), do: Runtime.stop_agent(agent)

  defp adjust(state, delta, expected) do
    signal = Agent.adjust_signal!(%{delta: delta})

    with {:ok, %{status: :committed}} <- AgentServer.call(state.agent, signal),
         ^expected <- score(state) do
      {:ok, state, [{"Signal", signal.type}, {"Demand score", to_string(expected)}]}
    else
      result -> {:error, {:unexpected_demand, result}}
    end
  end

  defp show_score(state), do: {:ok, state, [{"Demand score", to_string(score(state))}]}

  defp score(%{agent: agent}), do: AgentServer.snapshot(agent).agent.state.score
end
