defmodule JidoLab.Scenarios.RiskReview do
  use JidoLab.Scenario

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
      packages: ~w(jido jido_action),
      chapter: "Core",
      group: "Human review",
      title: "Review a missing risk section",
      description:
        "Verify a draft, record a review decision, and inspect its effect on the outcome.",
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
    {:ok, %{agent: Reviewer.instantiate!(id: "lab-review"), decision: decision}}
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
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp verify(state, risk, expected) do
    case Reviewer.cmd(state.agent, Reviewer.verify_signal!(%{risk: risk})) do
      {:ok, %{state: %{missing: ^expected}} = agent, []} ->
        {:ok, %{state | agent: agent},
         [{"Missing section", if(expected == "", do: "None", else: expected)}]}

      result ->
        {:error, {:unexpected_verification, result}}
    end
  end

  defp decide(%{decision: decision} = state) do
    case Reviewer.cmd(state.agent, Reviewer.decide_signal!(%{decision: decision})) do
      {:ok, %{state: %{decision: ^decision}} = agent, []} ->
        {:ok, %{state | agent: agent}, [{"Reviewer decision", decision}]}

      result ->
        {:error, {:unexpected_decision, result}}
    end
  end

  defp finish(%{agent: %{state: %{decision: "stop", missing: "Risk"}}} = state),
    do: {:ok, state, [{"Outcome", "Stopped with the risk section unresolved."}]}

  defp finish(%{agent: %{state: %{decision: "revise"}}} = state),
    do: verify(state, "The fixture can fail to load. Keep a local backup.", "")
end
