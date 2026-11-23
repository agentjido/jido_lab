defmodule Jido.Lab.CalendarSchedulingBot do
  use Jido.Lab.Scenario

  alias Jido.{Chat, Connect}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.CalendarSchedulingBot.Fixture

  defmodule Agent do
    use Jido.Agent, name: "lab_calendar_scheduling_bot"

    state do
      schema(
        Jido.Joi.object(%{
          proposal: Jido.Joi.map() |> Jido.Joi.default(%{}),
          status: Jido.Joi.string() |> Jido.Joi.default("waiting")
        })
      )
    end

    routes do
      signal_source("/lab/calendar-scheduler")

      route "lab.calendar.message", as: :message do
        action %{message: message},
          schema:
            Jido.Joi.object(%{
              message:
                Jido.Joi.object(%{
                  "room_id" => Jido.Joi.string(),
                  "sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()}),
                  "text" => Jido.Joi.string(),
                  "thread_id" => Jido.Joi.string() |> Jido.Joi.nullable()
                })
            }),
          context: context do
          Jido.Lab.CalendarSchedulingBot.handle(context.agent_state, message, context.fixture)
        end
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "calendar-scheduling-bot",
      primary_agent: %{
        module: Jido.Lab.CalendarSchedulingBot.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Find time across three calendars and recheck it when Slack approves.",
      packages: ~w(jido jido_chat jido_connect jido_connect_google_calendar),
      fixture: "Slack and Google Calendar fixtures with scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Propose a time and recheck it at approval", &prove/1}]

  def handle(
        %{status: "waiting"} = state,
        %{
          "room_id" => "C1",
          "thread_id" => thread,
          "sender" => %{"id" => "U1"},
          "text" => "schedule"
        },
        key
      )
      when is_binary(thread) do
    with {:ok, %{windows: [%{start: first, end: last}]}} <- availability(Fixture.range(), key),
         {:ok, _} <-
           Chat.send_text(Fixture.slack(key), "C1", "Proposed time #{first} to #{last}",
             thread_id: thread
           ) do
      {:ok,
       %{
         state
         | proposal: %{"start" => first, "end" => last, "thread" => thread},
           status: "proposed"
       }}
    end
  end

  def handle(
        %{status: "proposed", proposal: %{"thread" => thread} = slot} = state,
        %{
          "room_id" => "C1",
          "thread_id" => thread,
          "sender" => %{"id" => "U1"},
          "text" => "approve"
        },
        key
      ) do
    input = %{Fixture.range() | time_min: slot["start"], time_max: slot["end"]}

    case availability(input, key) do
      {:ok, %{windows: [%{start: first, end: last}]}} ->
        event = %{
          calendar_id: "anna",
          event_id: "labmeeting1",
          summary: "Fixture meeting",
          start: first,
          end: last,
          send_updates: "none"
        }

        with {:ok, %{event: %{id: "labmeeting1"}}} <-
               Connect.invoke(
                 Connect.Google.Calendar,
                 "google.calendar.event.create",
                 event,
                 Fixture.credentials(key)
               ) do
          {:ok, %{state | status: "scheduled"}}
        end

      {:ok, %{windows: []}} ->
        {:ok, %{state | status: "unavailable"}}

      {:error, _} = error ->
        error
    end
  end

  def handle(state, _message, _fixture), do: {:ok, state}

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

  defp availability(input, key) do
    Connect.invoke(
      Connect.Google.Calendar,
      "google.calendar.availability.find",
      input,
      Fixture.credentials(key)
    )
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
