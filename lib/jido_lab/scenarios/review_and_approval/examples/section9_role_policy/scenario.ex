defmodule Jido.Lab.Section9RolePolicy do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../../../../../spikes/section9/shared/proposal.ex",
      "../../../../../../spikes/section9/shared/role_policy.ex",
      "../../../../../../spikes/section9/shared/bounded_state.ex"
    ]

  alias Jido.Lab.Journeys.ReviewAndApproval.Agent

  alias Jido.Lab.Runtime
  alias Section9.{BoundedState, RolePolicy}

  @impl true
  def definition do
    %{
      id: "section9-role-policy",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.section9.evaluate_proposal")
      },
      packages: ~w(jido),
      summary:
        "Compare a permitted evaluation with an attempt to submit the evaluator’s own repair.",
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

  defp policy(state) do
    {:ok, state,
     [
       {"Permitted actions", Enum.join(RolePolicy.actions(:evaluator), ", ")},
       {"Proposed action", state.type}
     ]}
  end

  defp validate(state) do
    signal = Agent.evaluate_signal!(%{proposal: state.proposal})

    with {:ok, %{validation: result}} <-
           Runtime.with_agent(Agent, &Runtime.call(&1, signal), Agent.realm_options()) do
      evidence(state, signal, result)
    end
  end

  defp evidence(state, signal, result) do
    case {state.type, result} do
      {"evaluate_candidate", {:ok, %{"action" => %{"type" => "evaluate_candidate"}}}} ->
        {:ok, state,
         [{"Input signal", signal.type}, {"Decision", "Evaluator proposal accepted."}]}

      {"submit_candidate", {:error, {:action_not_allowed, :evaluator, "submit_candidate"}}} ->
        {:ok, state,
         [{"Input signal", signal.type}, {"Decision", "Evaluator submission refused."}]}

      {_type, result} ->
        {:error, {:unexpected_section9_proposal_result, result}}
    end
  end
end
