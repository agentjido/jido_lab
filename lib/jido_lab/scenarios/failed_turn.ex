defmodule JidoLab.Scenarios.FailedTurn do
  use JidoLab.Scenario, sources: ["../agent_runtime.ex"]

  alias Jido.AgentServer
  alias JidoLab.AgentRuntime

  defmodule RejectingAgent do
    use Jido.Agent, name: "lab_rejecting_agent"

    state do
      schema(Jido.Joi.object(%{accepted: Jido.Joi.integer() |> Jido.Joi.default(0)}))
    end

    routes do
      signal_source("/jido-lab/failed-turn")

      route "lab.turn.reject", as: :reject do
        action %{reason: reason}, schema: Jido.Joi.object(%{reason: Jido.Joi.string()}) do
          {:error, Jido.Error.execution_error(reason)}
        end
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "old-jido-failed-turn",
      packages: ~w(jido jido_signal),
      chapter: "Core",
      group: "Runtime",
      title: "Reject a turn before it commits",
      description:
        "Check that an accepted request can fail without advancing the agent revision.",
      guide: """
      This is the precommit case from the older **Failure outcomes and directives** example.
      Compare the turn status and the committed agent snapshot.
      """,
      fields: [%{id: "reason", label: "Rejection reason", default: "The request is incomplete"}]
    }
  end

  @impl true
  def setup(%{"reason" => reason}), do: {:ok, %{reason: reason}}

  @impl true
  def steps,
    do: [{"Send the rejection signal", &reject/1}, {"Check the committed revision", &verify/1}]

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp reject(state) do
    AgentRuntime.with_agent(RejectingAgent, fn agent ->
      before = AgentServer.snapshot(agent)
      signal = RejectingAgent.reject_signal!(%{reason: state.reason})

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
