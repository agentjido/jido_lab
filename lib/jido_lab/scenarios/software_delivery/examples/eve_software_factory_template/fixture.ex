defmodule Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Fixture do
  alias Jido.Chat
  alias Jido.Connect.{Connection, Context, CredentialLease}
  alias Jido.Lab.ACPFixture

  def observe(run) do
    ACPFixture.with_executable(fn root, executable ->
      id = Jido.Id.uuid7()

      {:ok, journal} =
        Agent.start_link(fn -> %{pr: [], posts: [], runs: [], merges: []} end, name: journal(id))

      try do
        with {:ok, result} <- run.(id, root, executable) do
          {:ok, Map.merge(result, effects(id))}
        end
      after
        Agent.stop(journal)
      end
    end)
  end

  def effects(id),
    do: Agent.get(journal(id), &Map.new(&1, fn {key, items} -> {key, Enum.reverse(items)} end))

  def record_run(id, prompt), do: report(id, :runs, prompt)

  def github(id) do
    connection =
      Connection.new!(%{
        id: "lab-factory-github",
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
        %{access_token: id, github_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def slack(id) do
    Chat.Client.new!(Chat.Slack.Adapter,
      id: "lab-factory-slack",
      credentials: %{bot_token: id},
      transport: __MODULE__
    )
  end

  def list_issues("example/lab", "open", _token) do
    {:ok,
     [
       %{
         number: 99,
         title: "Add setup instructions to README",
         url: "https://github.test/example/lab/issues/99",
         state: "open"
       }
     ]}
  end

  def create_pull_request("example/lab", attrs, id) do
    :ok = report(id, :pr, attrs)

    {:ok,
     %{
       number: 100,
       url: "https://github.test/example/lab/pull/100",
       state: "open",
       title: attrs.title
     }}
  end

  def send_message(id, room, text, opts) do
    :ok = report(id, :posts, %{room: room, thread: opts[:thread_ts], text: text})
    {:ok, %{"channel" => room, "ts" => "1700000000.000003", "text" => text, "user" => "B1"}}
  end

  def merge_pull_request("example/lab", number, _attrs, id) do
    :ok = report(id, :merges, number)
    {:error, :merges_disabled_for_fixture}
  end

  defp report(id, type, value) do
    Agent.update(journal(id), &Map.update!(&1, type, fn previous -> [value | previous] end))
  end

  defp journal(id), do: {:global, {__MODULE__, id}}
end
