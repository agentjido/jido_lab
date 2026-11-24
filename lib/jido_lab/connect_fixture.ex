defmodule Jido.Lab.ConnectFixture do
  @moduledoc "Builds a scoped GitHub fixture connection for Connect Actions."

  alias Jido.Connect.{Connection, Context, CredentialLease}
  alias Jido.Connect.GitHub.Client

  def github_options(id, opts \\ []) do
    # Connect checks pagination support before it calls the client.
    Code.ensure_loaded!(Client)
    tenant = Keyword.get(opts, :tenant, "lab")

    connection =
      Connection.new!(%{
        id: id,
        provider: :github,
        profile: :user,
        tenant_id: tenant,
        owner_type: :user,
        owner_id: "operator",
        status: :connected,
        scopes: ["repo"]
      })

    context =
      Context.new!(%{
        tenant_id: tenant,
        actor: %{type: :user, id: "operator"},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{access_token: Keyword.get(opts, :token, "fixture-token"), github_client: Client},
        expires_at:
          Keyword.get_lazy(opts, :expires_at, fn ->
            DateTime.add(DateTime.utc_now(), 3600, :second)
          end)
      )

    [context: context, credential_lease: lease]
  end
end
