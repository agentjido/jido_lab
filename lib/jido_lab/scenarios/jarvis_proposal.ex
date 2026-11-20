defmodule JidoLab.Scenarios.JarvisProposal do
  use JidoLab.Scenario,
    sources: [
      "../../../spikes/jarvis/shared/cognitive_proposal.ex",
      "../../../spikes/jarvis/shared/ghost_state.ex"
    ]

  alias Jarvis.Alice.{CognitiveProposal, GhostState}

  @impl true
  def definition do
    %{
      id: "jarvis-proposal",
      packages: ~w(jido_lab jason),
      chapter: "Agents",
      group: "Jarvis",
      title: "Validate Alice’s replacement state",
      description: "Use the Jarvis proposal parser to accept or reject a scripted model reply.",
      guide: """
      Jarvis uses a bounded replacement state on each Alice pulse. Run this example with
      a complete reply and with a missing focus field. The full Jarvis app also includes
      Chat, SQLite memory, timers, and a VSM review workflow.
      """,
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

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp inspect_reply(state) do
    {:ok, state,
     [{"Starting state", GhostState.render(state.initial)}, {"Model reply", state.proposal}]}
  end

  defp validate(state) do
    case {state.reply, CognitiveProposal.from_output(state.proposal)} do
      {"complete", {:ok, %{next_state: %{evidence: [_, _, _]} = next, next_wake: :wait}}} ->
        {:ok, state,
         [
           {"Decision", "Proposal accepted"},
           {"Next wake", "Wait"},
           {"Replacement state", GhostState.render(next)}
         ]}

      {"missing focus", {:error, {:invalid_ghost_field, :focus}}} ->
        {:ok, state,
         [
           {"Decision", "Proposal rejected. Focus is required."},
           {"Current state", GhostState.render(state.initial)}
         ]}

      {_reply, result} ->
        {:error, {:unexpected_jarvis_proposal_result, result}}
    end
  end
end
