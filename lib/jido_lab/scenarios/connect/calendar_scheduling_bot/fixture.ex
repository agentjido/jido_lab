defmodule Jido.Lab.CalendarSchedulingBot.Fixture do
  alias Jido.Chat
  alias Jido.Connect.{Connection, Context, CredentialLease}
  alias Jido.Connect.Google.Calendar.Normalizer

  @day "2026-11-23T"
  @calendars ["anna", "ben", "lee"]
  @thread "1700000000.000001"

  defp at(time), do: @day <> time <> ":00Z"

  def thread, do: @thread

  def range do
    %{
      calendar_ids: @calendars,
      time_min: at("09:00"),
      time_max: at("11:00"),
      duration_minutes: 30,
      max_windows: 1
    }
  end

  def collect(changed, run) do
    key = Jido.Id.uuid7()
    {:ok, journal} = Agent.start_link(fn -> %{changed: changed, calls: []} end, name: name(key))

    try do
      with {:ok, result} <- run.(key) do
        {:ok, Map.put(result, :calls, Agent.get(journal, &Enum.reverse(&1.calls)))}
      end
    after
      Agent.stop(journal)
    end
  end

  def slack(key) do
    Chat.Client.new!(Chat.Slack.Adapter,
      id: "lab-scheduler",
      credentials: %{bot_token: key},
      transport: __MODULE__
    )
  end

  def payload(action, message_id, user, thread) do
    %{
      "type" => "event_callback",
      "event_id" => "lab-#{message_id}",
      "event" => %{
        "type" => "message",
        "channel" => "C1",
        "user" => user,
        "ts" => message_id,
        "thread_ts" => thread,
        "text" => action
      }
    }
  end

  def credentials(key) do
    connection =
      Connection.new!(%{
        id: "lab-calendar",
        provider: :google,
        profile: :user,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: "operator",
        status: :connected,
        scopes: [
          "https://www.googleapis.com/auth/calendar.events.freebusy",
          "https://www.googleapis.com/auth/calendar.events"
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
        %{access_token: key, google_calendar_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def query_free_busy(%{calendar_ids: @calendars} = input, key) do
    changed = Agent.get(name(key), & &1.changed)
    recheck? = input.time_min == at("10:00")
    report(key, {:availability, input.calendar_ids, input.time_min, input.time_max})

    lee_busy =
      if changed and recheck?, do: [window("10:00", "10:30")], else: [window("10:30", "11:00")]

    Normalizer.free_busy(%{
      "timeMin" => input.time_min,
      "timeMax" => input.time_max,
      "calendars" => %{
        "anna" => %{"busy" => [window("09:00", "09:30")]},
        "ben" => %{"busy" => [window("09:30", "10:00")]},
        "lee" => %{"busy" => lee_busy}
      }
    })
  end

  def create_event(input, key) do
    report(key, {:event, Map.take(input, [:calendar_id, :event_id, :start, :end])})
    {:ok, %{id: input.event_id}}
  end

  def send_message(key, room, message, opts) do
    report(key, {:slack, room, opts[:thread_ts], message})
    {:ok, %{"channel" => room, "ts" => "1700000000.000003", "text" => message, "user" => "B1"}}
  end

  defp window(first, last), do: %{"start" => at(first), "end" => at(last)}

  defp report(key, call),
    do: Agent.update(name(key), &update_in(&1.calls, fn calls -> [call | calls] end))

  defp name(key), do: {:global, {__MODULE__, key}}
end
