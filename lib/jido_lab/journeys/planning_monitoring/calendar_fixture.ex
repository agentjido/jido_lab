defmodule Jido.Lab.Journeys.PlanningMonitoring.CalendarFixture do
  @moduledoc "Records calendar events at the provider interface."

  alias Jido.Connect.{Connection, Context, CredentialLease, Error}
  alias Jido.Connect.Google.Calendar.Normalizer

  def start(id, lose_reply? \\ false) do
    Agent.start_link(
      fn -> %{events: [], creates: 0, availability: [], lose_reply?: lose_reply?} end,
      name: name(id)
    )
  end

  def name(id), do: {:global, {__MODULE__, id}}
  def events(id), do: Agent.get(name(id), & &1.events)
  def creates(id), do: Agent.get(name(id), & &1.creates)
  def availability(id), do: Agent.get(name(id), & &1.availability)

  def cancel_event(id, event_id) do
    Agent.update(name(id), fn state ->
      events =
        Enum.map(state.events, fn event ->
          if event.event_id == event_id, do: Map.put(event, :status, "cancelled"), else: event
        end)

      %{state | events: events}
    end)
  end

  def calendar(id) do
    connection =
      Connection.new!(%{
        id: "lab-scheduling-calendar",
        provider: :google,
        profile: :user,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: "operator",
        status: :connected,
        scopes: [
          "https://www.googleapis.com/auth/calendar.events",
          "https://www.googleapis.com/auth/calendar.events.readonly",
          "https://www.googleapis.com/auth/calendar.events.freebusy"
        ]
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{type: :user, id: "operator"},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{access_token: id, google_calendar_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second)
      )

    %{id: "lab-review", options: [context: context, credential_lease: lease]}
  end

  def get_event(lookup, id) do
    case Enum.find(events(id), &(Map.take(&1, [:calendar_id, :event_id]) == lookup)) do
      nil -> {:error, Error.provider("Event not found", status: 404)}
      event -> public_event(event)
    end
  end

  def query_free_busy(%{calendar_ids: [calendar], time_min: start, time_max: finish} = input, id) do
    events =
      Agent.get_and_update(name(id), fn state ->
        {state.events, %{state | availability: [input | state.availability]}}
      end)

    busy =
      for event <- events,
          event.calendar_id == calendar,
          event.start < finish,
          start < event.end,
          do: %{"start" => event.start, "end" => event.end}

    Normalizer.free_busy(%{
      "timeMin" => start,
      "timeMax" => finish,
      "calendars" => %{calendar => %{"busy" => busy}}
    })
  end

  def create_event(input, id) do
    Agent.get_and_update(name(id), fn state ->
      next = %{state | creates: state.creates + 1}

      cond do
        Enum.any?(
          state.events,
          &(&1.calendar_id == input.calendar_id and &1.event_id == input.event_id)
        ) ->
          {{:error, Error.provider("Event already exists", status: 409)}, next}

        state.lose_reply? ->
          error =
            Error.provider("Calendar reply lost after creation",
              reason: :write_reply_lost,
              status: 503
            )

          {{:error, error}, %{next | events: [input | state.events], lose_reply?: false}}

        true ->
          {public_event(input), %{next | events: [input | state.events]}}
      end
    end)
  end

  defp public_event(input) do
    payload = %{
      "id" => input.event_id,
      "status" => Map.get(input, :status, "confirmed"),
      "start" => %{"dateTime" => offset(input.start)},
      "end" => %{"dateTime" => offset(input.end)}
    }

    Normalizer.event(payload, calendar_id: input.calendar_id)
  end

  defp offset(value) do
    {:ok, utc, 0} = DateTime.from_iso8601(value)
    DateTime.to_iso8601(utc, :extended, 3600)
  end
end
