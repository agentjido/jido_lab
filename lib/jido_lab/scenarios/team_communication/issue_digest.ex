defmodule Jido.Lab.Journeys.TeamCommunication.IssueDigest do
  alias Jido.Connect
  alias Jido.Connect.{Connection, Context, CredentialLease, GitHub}
  alias Jido.Lab.GitHubIssueDigest.Fixture

  def read(fixture, scopes, request) do
    connection =
      Connection.new!(%{
        id: "lab-github",
        provider: :github,
        profile: :user,
        tenant_id: "lab",
        owner_type: :user,
        owner_id: "operator",
        status: :connected,
        scopes: scopes
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{id: "operator", type: :user},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{access_token: fixture, github_client: Fixture},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    case Connect.invoke(GitHub, "github.issue.list", request,
           context: context,
           credential_lease: lease
         ) do
      {:ok, %{issues: issues}} ->
        {:ok, %{issues: issues}}

      {:error, error} ->
        {:error, Jido.Error.execution_error("GitHub issue list failed", reason: error.reason)}
    end
  end
end
