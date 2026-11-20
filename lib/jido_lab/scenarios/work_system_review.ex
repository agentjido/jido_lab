defmodule JidoLab.Scenarios.WorkSystemReview do
  use JidoLab.Scenario,
    sources: [
      "../../../spikes/jido_work_system/shared/missing_risk_section.ex",
      "../../../spikes/jido_work_system/shared/scenario.ex"
    ]

  alias JidoWorkSystem.Scenarios.{MissingRiskSection, Scenario}

  @impl true
  def definition do
    %{
      id: "work-system-review",
      packages: ~w(jido_lab),
      chapter: "Work systems",
      group: "Jido Work System",
      title: "Choose what happens after a failed review",
      description:
        "Follow the work-system story to the owner’s decision and see the result of each choice.",
      guide: """
      The work cell writes a release note without a risk section. Follow the same story
      definition used by the standalone simulation. You can request a revision or end
      the run. Compare the recorded steps and final state.
      """,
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
    {:ok, %{story: MissingRiskSection.definition(), choice: choice}}
  end

  @impl true
  def steps do
    [
      {"Follow the review to the decision", &review/1},
      {"Apply the owner’s decision", &choose/1},
      {"Check the final state", &verify/1}
    ]
  end

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp review(state) do
    case advance(state.story, 0, []) do
      {:choice, cursor, choices, [:verify_fail | _] = events} ->
        {:ok, Map.put(state, :cursor, cursor),
         [
           {"Review", "Failed. The risk section is missing."},
           {"Steps", format_steps(events)},
           {"Choices", choices |> Enum.sort() |> Enum.join(", ")}
         ]}

      result ->
        {:error, {:unexpected_review, result}}
    end
  end

  defp choose(state) do
    case Scenario.choose(state.story, state.cursor, state.choice) do
      {:beat, beat, status} ->
        {:ok, Map.merge(state, %{status: status, beat: beat}),
         [{"Owner decision", to_string(beat)}, {"Run status", to_string(status)}]}

      {:error, _reason} = error ->
        error
    end
  end

  defp verify(%{choice: "end_run", beat: :end_run, status: :ended} = state) do
    {:ok, state, [{"Outcome", "Run ended before revision."}]}
  end

  defp verify(%{choice: "request_revision", beat: :request_revision, status: :running} = state) do
    case advance(state.story, state.cursor + 1, []) do
      {:complete, [:accept_after_rework, :verify_revised | _] = events} ->
        {:ok, state,
         [{"Outcome", "Revised note passed and was accepted."}, {"Steps", format_steps(events)}]}

      result ->
        {:error, {:unexpected_revision, result}}
    end
  end

  defp verify(state), do: {:error, {:unexpected_owner_decision, state.beat, state.status}}

  defp advance(story, cursor, events) do
    case Scenario.next(story, cursor) do
      {:beat, beat} -> advance(story, cursor + 1, [beat | events])
      {:choice, choices} -> {:choice, cursor, choices, events}
      :complete -> {:complete, events}
      other -> {:error, other}
    end
  end

  defp format_steps(events), do: events |> Enum.reverse() |> Enum.join(" → ")
end
