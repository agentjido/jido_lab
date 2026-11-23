defmodule Jido.Lab.JarvisProposal do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../../../../../spikes/jarvis/shared/cognitive_proposal.ex",
      "../../../../../../spikes/jarvis/shared/ghost_state.ex"
    ]

  alias Jido.Lab.TurnMemory.IncidentAgent

  alias Jarvis.Alice.GhostState
  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "jarvis-proposal",
      primary_agent: %{
        module: IncidentAgent,
        file: "agent.ex",
        focus: ~s(route "lab.jarvis.review_proposal")
      },
      packages: ~w(jido jason),
      summary: "Use the Jarvis proposal parser to accept or reject a scripted model reply.",
      fields: [
        %{
          id: "reply",
          label: "Model reply",
          default: "complete",
          choices: ["complete", "missing focus"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"reply" => reply}) do
    initial = GhostState.initial("The checkout queue is growing.")

    next_state =
      initial
      |> GhostState.to_map()
      |> Map.merge(%{
        focus: "Check the upstream pool.",
        evidence: [
          "Queue increased",
          "Pool wait increased",
          "No deployment",
          "Fourth observation"
        ]
      })

    next_state = if reply == "missing focus", do: Map.delete(next_state, :focus), else: next_state

    proposal = %{
      narrative: "The queue and pool wait both increased.",
      next_state: next_state,
      memories: ["Pool wait increased."],
      next_wake: "wait"
    }

    {:ok, %{initial: initial, reply: reply, proposal: Jason.encode!(proposal, pretty: true)}}
  end

  @impl true
  def steps,
    do: [
      {"Inspect the scripted model reply", &inspect_reply/1},
      {"Validate the proposal", &validate/1}
    ]

  defp inspect_reply(state) do
    {:ok, state,
     [{"Starting state", GhostState.render(state.initial)}, {"Model reply", state.proposal}]}
  end

  defp validate(state) do
    signal = IncidentAgent.review_signal!(%{proposal: state.proposal})

    with {:ok, %{validation: result}} <-
           Runtime.with_agent(IncidentAgent, &Runtime.call(&1, signal)) do
      evidence(state, signal, result)
    end
  end

  defp evidence(state, signal, result) do
    case {state.reply, result} do
      {"complete", {:ok, %{next_state: %{evidence: [_, _, _]} = next, next_wake: :wait}}} ->
        {:ok, state,
         [
           {"Input signal", signal.type},
           {"Decision", "Proposal accepted"},
           {"Next wake", "Wait"},
           {"Replacement state", GhostState.render(next)}
         ]}

      {"missing focus", {:error, {:invalid_ghost_field, :focus}}} ->
        {:ok, state,
         [
           {"Input signal", signal.type},
           {"Decision", "Proposal rejected. Focus is required."},
           {"Current state", GhostState.render(state.initial)}
         ]}

      {_reply, result} ->
        {:error, {:unexpected_jarvis_proposal_result, result}}
    end
  end
end
