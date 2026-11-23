defmodule Jido.Lab.DurableGoalsCoach do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../goal_store.ex"]

  alias Jido.Lab.DurableGoalsCoach.Agent

  alias Jido.AgentServer
  alias Jido.Lab.DurableGoalsCoach.Store
  alias Jido.Lab.ScriptedReview

  def runtime_child do
    {Jido,
     name: __MODULE__,
     namespace: "jido-lab/goals-coach",
     persistence: {AshJido.Persistence.Adapter, resource: Store}}
  end

  @impl true
  def definition do
    %{
      id: "durable-goals-coach",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.goals_coach.change")},
      summary:
        "Restore a revised goal from Ash-backed persistence and prepare the next check-in.",
      packages: ~w(jido ash_jido),
      fixture: "Ash ETS store and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Change the goal, restart, and check in", &prove/1}]

  def exercise(next_goal) do
    with {:ok, address} <- Jido.agent_address(__MODULE__, Jido.Id.uuid7()),
         {:ok, ^address} <-
           Jido.create_agent(__MODULE__, address, Agent, state: %{goal: "Walk twice a week"}) do
      try do
        restart_and_check_in(address, next_goal)
      after
        Jido.stop_agent(__MODULE__, address.id)
        Jido.delete_agent(__MODULE__, address)
      end
    end
  end

  defp restart_and_check_in(address, next_goal) do
    with {:ok, initial} <- Jido.activate_agent(__MODULE__, address),
         :ok <- AgentServer.await_ready(initial),
         {:ok, %{status: :committed, reply: %{data: %{prompt: before}}}} <-
           AgentServer.call(initial, Agent.check_in_signal!(%{})),
         {:ok, status, revision} <- change_goal(initial, next_goal),
         :ok <- Jido.stop_agent(__MODULE__, initial),
         false <- Process.alive?(initial),
         {:ok, restored} when restored != initial <- Jido.activate_agent(__MODULE__, address),
         :ok <- AgentServer.await_ready(restored),
         %{agent_revision: ^revision, agent: %{state: %{goal: goal}}} <-
           AgentServer.snapshot(restored),
         {:ok, %{status: :committed, reply: %{data: %{prompt: after_restart}}}} <-
           AgentServer.call(restored, Agent.check_in_signal!(%{})) do
      {:ok, %{before: before, after_restart: after_restart, goal: goal, update_status: status}}
    else
      other -> {:error, {:goals_coach_restart_failed, other}}
    end
  end

  defp change_goal(agent, goal) do
    with {:ok, %{status: status}} when status in [:committed, :failed] <-
           AgentServer.call(agent, Agent.change_signal!(%{goal: goal})) do
      {:ok, status, AgentServer.snapshot(agent).agent_revision}
    end
  end

  defp prove(state) do
    with {:ok, %{update_status: :committed} = evidence} <- exercise("Walk four times a week"),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the prompt after restart asks about the revised goal.",
             evidence,
             "The next check-in uses the revised goal."
           ) do
      {:ok, state,
       [
         {"First check-in", evidence.before},
         {"Check-in after restart", evidence.after_restart},
         {"Scripted model review", review}
       ]}
    end
  end
end
