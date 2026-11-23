defmodule Jido.Lab.FailedTurn do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../../../runtime.ex"]

  alias Jido.Lab.TurnMemory.IncidentAgent

  alias Jido.AgentServer
  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "old-jido-failed-turn",
      primary_agent: %{
        module: IncidentAgent,
        file: "agent.ex",
        focus: ~s(route "lab.turn.reject")
      },
      packages: ~w(jido jido_signal),
      summary: "Check that an accepted request can fail without advancing the agent revision.",
      fields: [%{id: "reason", label: "Rejection reason", default: "The request is incomplete"}]
    }
  end

  @impl true
  def setup(%{"reason" => reason}), do: {:ok, %{reason: reason}}

  @impl true
  def steps,
    do: [{"Send the rejection signal", &reject/1}, {"Check the committed revision", &verify/1}]

  defp reject(state) do
    Runtime.with_agent(IncidentAgent, fn agent ->
      before = AgentServer.snapshot(agent)
      signal = IncidentAgent.reject_signal!(%{reason: state.reason})

      case AgentServer.call(agent, signal) do
        {:ok, %{status: :failed}} ->
          after_turn = AgentServer.snapshot(agent)

          {:ok, Map.merge(state, %{before: before, after: after_turn}),
           [{"Turn status", "Failed"}]}

        result ->
          {:error, {:expected_failed_turn, result}}
      end
    end)
  end

  defp verify(state) do
    if state.before.agent_revision == state.after.agent_revision and
         state.before.agent.state == state.after.agent.state do
      {:ok, state, [{"Check", "The agent state and revision stayed the same."}]}
    else
      {:error, :unexpected_commit}
    end
  end
end
