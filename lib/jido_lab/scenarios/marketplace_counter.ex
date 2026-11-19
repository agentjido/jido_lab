defmodule JidoLab.Scenarios.MarketplaceCounter do
  use JidoLab.Scenario

  defmodule Counter do
    use Jido.Agent, name: "lab_marketplace_counter"

    state do
      schema(Jido.Joi.object(%{count: Jido.Joi.integer() |> Jido.Joi.default(0)}))
    end

    routes do
      signal_source("/jido-lab/marketplace")
      route("lab.counter.increment", __MODULE__.Increment, as: :increment)
    end

    defmodule Increment do
      use Jido.Action,
        name: "lab_marketplace_increment",
        schema: Jido.Joi.object(%{by: Jido.Joi.integer()})

      @impl true
      def run(%{by: amount}, context), do: {:ok, %{count: context.agent_state.count + amount}}
    end
  end

  @impl true
  def definition do
    %{
      id: "marketplace-counter",
      chapter: "Marketplace",
      group: "Agent state",
      title: "Increment a Marketplace counter",
      description: "Apply the original counter pattern with two Jido v3 actions.",
      guide: """
      Choose an increment. Run the same action twice and inspect the count after each step.
      The second action sees the state returned by the first.
      """,
      fields: [%{id: "amount", label: "Increment", default: "2", choices: ["1", "2", "5", "10"]}]
    }
  end

  @impl true
  def setup(%{"amount" => amount}) do
    {:ok,
     %{agent: Counter.instantiate!(id: "marketplace-counter"), amount: String.to_integer(amount)}}
  end

  @impl true
  def steps,
    do: [{"Apply the first increment", &increment(&1, 1)}, {"Apply it again", &increment(&1, 2)}]

  @impl true
  def commands, do: [{"count", "Inspect count", &show_count/1}]

  @impl true
  def close(_state), do: :ok

  defp increment(state, times) do
    expected = state.amount * times
    signal = Counter.increment_signal!(%{by: state.amount})

    case Counter.cmd(state.agent, signal) do
      {:ok, %{state: %{count: ^expected}} = agent, []} ->
        show_count(%{state | agent: agent})

      result ->
        {:error, {:unexpected_count, result}}
    end
  end

  defp show_count(state),
    do: {:ok, state, [{"Count", Integer.to_string(state.agent.state.count)}]}
end
