defmodule Jido.Lab.EveTemplates.EveContentAgentTemplate.Fixture do
  alias Jido.Chat
  alias Jido.Connect.{Connection, Context, CredentialLease}

  @source "release-source"
  @url "https://notion.test/release-source"
  @writer "UWRITER"

  def source, do: @source
  def writer, do: @writer

  def observe(run) do
    key = Jido.Id.uuid7()

    {:ok, journal} =
      Agent.start_link(fn -> %{revision: "2026-11-23T09:00:00Z", hours: 24, writes: []} end,
        name: name(key)
      )

    try do
      run.(key)
    after
      Agent.stop(journal)
    end
  end

  def advance(key) do
    Agent.update(name(key), &%{&1 | revision: "2026-11-23T10:00:00Z", hours: 48})
  end

  def writes(key), do: Agent.get(name(key), &Enum.reverse(&1.writes))

  def request(event) do
    client =
      Chat.Client.new!(Chat.Slack.Adapter,
        id: "lab-release-notes",
        credentials: %{bot_token: "slack-fixture"}
      )

    Chat.normalize(client, %{
      "type" => "event_callback",
      "event_id" => event,
      "event" => %{
        "type" => "message",
        "channel" => "CRELEASE",
        "user" => @writer,
        "ts" => "1700000000.000002",
        "thread_ts" => "1700000000.000001",
        "text" => "Draft release notes from the approved source."
      }
    })
  end

  def options(key, actor) do
    connection =
      Connection.new!(%{
        id: "lab-notion-#{actor}",
        provider: :notion,
        profile: :internal_token,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: actor,
        status: :connected,
        scopes: ["read_content", "insert_content"]
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{id: actor, type: :app_user},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{api_key: key <> ":" <> actor, notion_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def get_page(@source, token) do
    [key, @writer] = String.split(token, ":", parts: 2)
    state = Agent.get(name(key), & &1)

    {:ok,
     %{
       id: @source,
       url: @url,
       last_edited_time: state.revision,
       properties: %{"Retention hours" => %{"number" => state.hours}}
     }}
  end

  def create_page(input, token) do
    [key, @writer] = String.split(token, ":", parts: 2)

    Agent.get_and_update(name(key), fn state ->
      id = "published-#{length(state.writes) + 1}"
      write = %{id: id, actor: @writer, input: input}
      {{:ok, %{id: id}}, %{state | writes: [write | state.writes]}}
    end)
  end

  defp name(key), do: {:global, {__MODULE__, key}}
end
