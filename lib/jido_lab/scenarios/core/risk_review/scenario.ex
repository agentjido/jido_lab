defmodule Jido.Lab.RiskReview do
  use Jido.Lab.Scenario

  alias Jido.AgentServer
  alias Jido.Lab.Runtime

  defmodule Reviewer do
    use Jido.Agent, name: "lab_risk_reviewer"

    state do
      schema(
        Jido.Joi.object(%{
          decision: Jido.Joi.string() |> Jido.Joi.default("pending"),
          missing: Jido.Joi.string() |> Jido.Joi.default("")
        })
      )
    end

    routes do
      signal_source("/jido-lab/risk-review")

      route "lab.risk.verify", as: :verify do
        action %{risk: risk},
          schema: Jido.Joi.object(%{risk: Jido.Joi.string()}),
          context: context do
          {:ok,
           %{context.agent_state | missing: if(String.trim(risk) == "", do: "Risk", else: "")}}
        end
      end

      route "lab.risk.decide", as: :decide do
        action %{decision: decision},
          schema: Jido.Joi.object(%{decision: Jido.Joi.enum(["revise", "stop"])}),
          context: context do
          if context.agent_state.missing == "Risk" do
            {:ok, %{context.agent_state | decision: decision}}
          else
            {:error, Jido.Error.validation_error("No missing risk section to review")}
          end
        end
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "v3-review-risk",
      primary_agent: %{module: Reviewer, file: "scenario.ex", focus: "defmodule Reviewer do"},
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
    with {:ok, agent} <- Runtime.start_agent(Reviewer) do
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
    signal = Reviewer.verify_signal!(%{risk: risk})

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
    signal = Reviewer.decide_signal!(%{decision: decision})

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
