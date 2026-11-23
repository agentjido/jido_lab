defmodule Jido.Lab.CalendarSchedulingBot do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../scheduling.ex"]

  alias Jido.Chat
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.Journeys.CustomerCoordination.Agent
  alias Jido.Lab.CalendarSchedulingBot.Fixture

  @impl true
  def definition do
    %{
      id: "calendar-scheduling-bot",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.calendar.message")
      },
      summary: "Find time across three calendars and recheck it when Slack approves.",
      packages: ~w(jido jido_chat jido_connect jido_connect_google_calendar),
      fixture: "Slack and Google Calendar fixtures with scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Propose a time and recheck it at approval", &prove/1}]

  def exercise(changed) do
    Fixture.collect(changed, fn key ->
      Runtime.with_agent(Agent, fn agent ->
        thread = Fixture.thread()

        with :ok <- ingest(agent, key, "schedule", "1700000000.000002", "U1", thread),
             %{agent: %{state: proposed}} <- Jido.AgentServer.snapshot(agent),
             :ok <- ingest(agent, key, "approve", "1700000000.000004", "U2", thread),
             :ok <- ingest(agent, key, "approve", "1700000000.000005", "U1", "1700000000.000099"),
             :ok <- ingest(agent, key, "approve", "1700000000.000006", "U1", thread),
             :ok <- ingest(agent, key, "approve", "1700000000.000006", "U1", thread) do
          %{agent: %{state: finished}} = Jido.AgentServer.snapshot(agent)
          {:ok, %{proposed: proposed, finished: finished}}
        end
      end)
    end)
  end

  defp ingest(agent, key, action, id, user, thread) do
    with {:ok, %{signals: [message]}} <-
           Chat.normalize(Fixture.slack(key), Fixture.payload(action, id, user, thread)),
         {:ok, %{status: :committed}} <-
           Jido.AgentServer.call(agent, Agent.message_signal!(%{message: message.data}),
             context: %{fixture: key}
           ) do
      :ok
    end
  end

  defp prove(state) do
    with {:ok, scheduled} <- exercise(false),
         {:ok, unavailable} <- exercise(true),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the approved slot is rechecked and a changed slot makes no event.",
             %{
               scheduled:
                 update_in(scheduled.calls, &Enum.map(&1, fn call -> Tuple.to_list(call) end)),
               unavailable:
                 update_in(unavailable.calls, &Enum.map(&1, fn call -> Tuple.to_list(call) end))
             },
             "The fixture created one confirmed event and rejected the changed time."
           ) do
      {:ok, state,
       [
         {"Proposed UTC start", scheduled.proposed.proposal["start"]},
         {"Approved slot", scheduled.finished.status},
         {"Changed slot", unavailable.finished.status},
         {"Scripted model review", review}
       ]}
    end
  end
end
