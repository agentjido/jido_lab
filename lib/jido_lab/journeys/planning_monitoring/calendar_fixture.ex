defmodule Jido.Lab.Journeys.PlanningMonitoring.CalendarFixture do
  @moduledoc "Records calendar events at the provider interface."

  alias Jido.Connect.{Connection, Context, CredentialLease}

  def start(id), do: Agent.start_link(fn -> [] end, name: name(id))
  def name(id), do: {:global, {__MODULE__, id}}
  def events(id), do: Agent.get(name(id), & &1)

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
        scopes: ["https://www.googleapis.com/auth/calendar.events"]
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

  def create_event(input, id) do
    Agent.update(name(id), &[input | &1])
    {:ok, %{id: input.event_id}}
  end
end
