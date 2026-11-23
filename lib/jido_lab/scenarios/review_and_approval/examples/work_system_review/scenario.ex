defmodule Jido.Lab.WorkSystemReview do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../../../../../spikes/jido_work_system/shared/missing_risk_section.ex",
      {"work_system_scenario.ex", "../../../../../../spikes/jido_work_system/shared/scenario.ex"}
    ]

  alias Jido.Lab.Journeys.ReviewAndApproval.Agent

  alias Jido.Lab.Runtime
  alias JidoWorkSystem.Scenarios.MissingRiskSection

  @impl true
  def definition do
    %{
      id: "work-system-review",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.work_review.advance")
      },
      packages: ~w(jido),
      summary:
        "Follow the work-system story to the owner’s decision and see the result of each choice.",
      fields: [
        %{
          id: "decision",
          label: "Owner decision",
          default: "Request revision",
          choices: ["Request revision", "End run"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"decision" => decision}) do
    choice = if decision == "End run", do: "end_run", else: "request_revision"

    with {:ok, agent} <- Runtime.start_agent(Agent, Agent.realm_options()) do
      {:ok, %{agent: agent, story: MissingRiskSection.definition(), choice: choice}}
    end
  end

  @impl true
  def close(state), do: Runtime.stop_agent(state.agent)

  @impl true
  def steps do
    [
      {"Follow the review to the decision", &review/1},
      {"Apply the owner’s decision", &choose/1},
      {"Check the final state", &verify/1}
    ]
  end

  defp review(state) do
    signal = Agent.advance_signal!(%{})

    case call(state, signal) do
      {:ok, %{result: {:choice, _, choices, [:verify_fail | _] = events}}} ->
        {:ok, state,
         [
           {"Input signal", signal.type},
           {"Review", "Failed. The risk section is missing."},
           {"Steps", format_steps(events)},
           {"Choices", choices |> Enum.sort() |> Enum.join(", ")}
         ]}

      result ->
        {:error, {:unexpected_review, result}}
    end
  end

  defp choose(state) do
    signal = Agent.decide_work_review_signal!(%{choice: state.choice})

    with {:ok, %{beat: beat, status: status}} <- call(state, signal) do
      {:ok, Map.merge(state, %{status: status, beat: beat}),
       [
         {"Input signal", signal.type},
         {"Owner decision", to_string(beat)},
         {"Run status", to_string(status)}
       ]}
    end
  end

  defp verify(%{choice: "end_run", beat: :end_run, status: :ended} = state) do
    {:ok, state, [{"Outcome", "Run ended before revision."}]}
  end

  defp verify(%{choice: "request_revision", beat: :request_revision, status: :running} = state) do
    signal = Agent.advance_signal!(%{})

    case call(state, signal) do
      {:ok, %{result: {:complete, [:accept_after_rework, :verify_revised | _] = events}}} ->
        {:ok, state,
         [
           {"Input signal", signal.type},
           {"Outcome", "Revised note passed and was accepted."},
           {"Steps", format_steps(events)}
         ]}

      result ->
        {:error, {:unexpected_revision, result}}
    end
  end

  defp verify(state), do: {:error, {:unexpected_owner_decision, state.beat, state.status}}

  defp call(state, signal), do: Runtime.call(state.agent, signal, context: %{story: state.story})

  defp format_steps(events), do: events |> Enum.reverse() |> Enum.join(" → ")
end
