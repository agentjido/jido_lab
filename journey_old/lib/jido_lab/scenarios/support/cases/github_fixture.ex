defmodule Jido.Lab.Journeys.Support.GitHubFixture do
  alias Jido.Connect.{Connection, Context, CredentialLease}
  alias Jido.Signal.Bus

  def observe(run) do
    key = Jido.Id.uuid7()
    {:ok, bus} = Bus.start_link(name: "case-issue-#{key}")
    {:ok, journal} = Agent.start_link(fn -> [] end, name: name(key))
    Process.put({__MODULE__, :bus}, bus)

    try do
      with {:ok, evidence} <- run.(bus, key) do
        {:ok, Map.put(evidence, :writes, Agent.get(journal, &Enum.reverse/1))}
      end
    after
      Process.delete({__MODULE__, :bus})
      Agent.stop(journal)
      GenServer.stop(bus)
    end
  end

  def bus, do: Process.get({__MODULE__, :bus})

  def credentials(key) do
    connection =
      Connection.new!(%{
        id: "lab-case-issue",
        provider: :github,
        profile: :user,
        tenant_id: "lab",
        owner_type: :user,
        owner_id: "operator",
        status: :connected,
        scopes: ["repo"]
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
        %{access_token: key, github_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def create_issue("example/lab", %{title: title, body: body}, key) do
    :ok = Agent.update(name(key), &[%{title: title, body: body} | &1])

    {:ok,
     %{number: 73, url: "https://github.test/example/lab/issues/73", title: title, state: "open"}}
  end

  defp name(key), do: {:global, {__MODULE__, key}}
end
