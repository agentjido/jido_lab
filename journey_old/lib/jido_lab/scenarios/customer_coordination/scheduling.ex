defmodule Jido.Lab.Journeys.CustomerCoordination.Scheduling do
  alias Jido.{Chat, Connect}
  alias Jido.Lab.CalendarSchedulingBot.Fixture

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

  defp availability(input, key) do
    Connect.invoke(
      Connect.Google.Calendar,
      "google.calendar.availability.find",
      input,
      Fixture.credentials(key)
    )
  end
end
