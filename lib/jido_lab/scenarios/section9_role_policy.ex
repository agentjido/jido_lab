defmodule JidoLab.Scenarios.Section9RolePolicy do
  use JidoLab.Scenario,
    sources: [
      "../../../spikes/section9/shared/proposal.ex",
      "../../../spikes/section9/shared/role_policy.ex",
      "../../../spikes/section9/shared/bounded_state.ex"
    ]

  alias Section9.{BoundedState, Proposal, RolePolicy}

  @impl true
  def definition do
    %{
      id: "section9-role-policy",
      packages: ~w(jido_lab),
      chapter: "Work systems",
      group: "Section 9",
      title: "Check a Section 9 evaluator proposal",
      description:
        "Compare a permitted evaluation with an attempt to submit the evaluator’s own repair.",
      guide: """
      Section 9 checks the proposed action and replacement state before it writes to its
      ledger. The evaluator can evaluate a candidate. The implementer owns candidate
      submission. This example exercises that same check with a scripted proposal.
      """,
      fields: [
        %{
          id: "action",
          label: "Evaluator action",
          default: "Evaluate candidate",
          choices: ["Evaluate candidate", "Submit candidate"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"action" => action}) do
    type = if action == "Submit candidate", do: "submit_candidate", else: "evaluate_candidate"

    proposal = %{
      "narrative" => "The repair is ready for review.",
      "next_state" => BoundedState.initial(:evaluator),
      "action" => %{"type" => type}
    }

    {:ok, %{proposal: proposal, type: type}}
  end

  @impl true
  def steps,
    do: [
      {"Inspect evaluator permissions", &policy/1},
      {"Validate the proposed action", &validate/1}
    ]

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp policy(state) do
    {:ok, state,
     [
       {"Permitted actions", Enum.join(RolePolicy.actions(:evaluator), ", ")},
       {"Proposed action", state.type}
     ]}
  end

  defp validate(state) do
    case {state.type, Proposal.validate(:evaluator, state.proposal)} do
      {"evaluate_candidate", {:ok, %{"action" => %{"type" => "evaluate_candidate"}}}} ->
        {:ok, state, [{"Decision", "Evaluator proposal accepted."}]}

      {"submit_candidate", {:error, {:action_not_allowed, :evaluator, "submit_candidate"}}} ->
        {:ok, state, [{"Decision", "Evaluator submission refused."}]}

      {_type, result} ->
        {:error, {:unexpected_section9_proposal_result, result}}
    end
  end
end
