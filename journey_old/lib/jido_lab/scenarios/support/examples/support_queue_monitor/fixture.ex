defmodule Jido.Lab.SupportQueueMonitor.Fixture do
  alias Jido.Connect.{Connection, Context, CredentialLease}

  def credentials(fixture) do
    connection =
      Connection.new!(%{
        id: "lab-zendesk",
        provider: :zendesk,
        profile: :api_token,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: "operator",
        status: :connected,
        scopes: ["read", "tickets:read"]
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
        %{api_key: fixture, zendesk_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def list_tickets("ready", _options) do
    {:ok,
     %{
       items: [
         %{id: 40, status: "open"},
         %{id: 41, status: "pending"},
         %{id: 42, status: "open"}
       ],
       count: 3,
       next_page: nil,
       previous_page: nil
     }}
  end

  def list_tickets("unavailable", _options) do
    {:error,
     %Jido.Connect.Error.ProviderError{
       message: "Zendesk fixture is unavailable",
       provider: :zendesk,
       reason: :http_error,
       status: 503
     }}
  end
end
