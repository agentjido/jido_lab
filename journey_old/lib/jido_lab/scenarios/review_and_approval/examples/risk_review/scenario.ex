defmodule Jido.Lab.RiskReview do
  use Jido.Lab.Scenario, sources: ["../../agent.ex"]

  alias Jido.Lab.Journeys.ReviewAndApproval.Agent

  alias Jido.AgentServer
  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "v3-review-risk",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.risk.verify")},
      packages: ~w(jido jido_action),
      summary: "Verify a draft, record a review decision, and inspect its effect on the outcome.",
      fields: [
        %{
          id: "decision",
          label: "Reviewer decision",
          default: "revise",
          choices: ["revise", "stop"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"decision" => decision}) do
    with {:ok, agent} <- Runtime.start_agent(Agent, Agent.realm_options()) do
      {:ok, %{agent: agent, decision: decision}}
    end
  end

  @impl true
  def steps do
    [
      {"Verify the initial draft", &verify(&1, "", "Risk")},
      {"Record the review decision", &decide/1},
      {"Check the outcome", &finish/1}
    ]
  end

  @impl true
  def close(%{agent: agent}), do: Runtime.stop_agent(agent)

  defp verify(state, risk, expected) do
    signal = Agent.verify_signal!(%{risk: risk})

    with {:ok, %{status: :committed}} <- AgentServer.call(state.agent, signal),
         %{missing: ^expected} <- review_state(state) do
      {:ok, state,
       [
         {"Signal", signal.type},
         {"Missing section", if(expected == "", do: "None", else: expected)}
       ]}
    else
      result ->
        {:error, {:unexpected_verification, result}}
    end
  end

  defp decide(%{decision: decision} = state) do
    signal = Agent.decide_signal!(%{decision: decision})

    with {:ok, %{status: :committed}} <- AgentServer.call(state.agent, signal),
         %{decision: ^decision} <- review_state(state) do
      {:ok, state, [{"Signal", signal.type}, {"Reviewer decision", decision}]}
    else
      result ->
        {:error, {:unexpected_decision, result}}
    end
  end

  defp finish(state) do
    case review_state(state) do
      %{decision: "stop", missing: "Risk"} ->
        {:ok, state, [{"Outcome", "Stopped with the risk section unresolved."}]}

      %{decision: "revise"} ->
        verify(state, "The fixture can fail to load. Keep a local backup.", "")

      result ->
        {:error, {:unexpected_review_state, result}}
    end
  end

  defp review_state(%{agent: agent}), do: AgentServer.snapshot(agent).agent.state
end
