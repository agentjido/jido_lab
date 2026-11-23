defmodule Jido.Lab.EveTemplates.EveContentfulAgentTemplate.Fixture do
  import Plug.Conn

  alias Jido.Chat
  alias Jido.Connect.{Connection, Context, CredentialLease}

  @entry "release-note"
  @path "/spaces/lab/environments/staging/entries/#{@entry}/published"
  @editor "UEDITOR"
  @due ~U[2026-11-23 13:00:00Z]

  def editor, do: @editor
  def due, do: @due

  def url(entry),
    do:
      "https://contentful.test/spaces/lab/environments/staging/entries/#{URI.encode(entry, &URI.char_unreserved?/1)}/published"

  def observe(run) do
    initial = %{id: @entry, title: "November release", version: 7, due: @due}
    {:ok, store} = Agent.start_link(fn -> %{entry: initial, attempts: [], published: []} end)

    try do
      run.(store)
    after
      Agent.stop(store)
    end
  end

  def advance(store) do
    Agent.update(store, fn state ->
      update_in(
        state.entry,
        &%{&1 | version: &1.version + 1, title: "November maintenance release"}
      )
    end)
  end

  def entry(store), do: Agent.get(store, & &1.entry)
  def evidence(store), do: Agent.get(store, &Map.take(&1, [:attempts, :published]))

  def options(store) do
    connection =
      Connection.new!(%{
        id: "lab-contentful-editor",
        provider: :lab_contentful,
        profile: :editor_token,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: @editor,
        status: :connected,
        scopes: ["entries:publish"]
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{type: :app_user, id: @editor},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{api_key: "lab-editor-token"},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease, provider_client: store]
  end

  def approve(actor, plan_id) do
    client =
      Chat.Client.new!(Chat.Slack.Adapter,
        id: "lab-contentful-approval",
        credentials: %{bot_token: "slack-fixture"}
      )

    Chat.normalize(client, %{
      "type" => "block_actions",
      "action_ts" => "1700000000.000009",
      "channel" => %{"id" => "CEDITORIAL"},
      "message" => %{"ts" => "1700000000.000008"},
      "user" => %{"id" => actor},
      "actions" => [%{"type" => "button", "action_id" => "publish_entry", "value" => plan_id}]
    })
  end

  def init(store), do: store

  def call(%{method: "PUT", request_path: @path} = conn, store) do
    [version] = get_req_header(conn, "x-contentful-version")
    actor = actor(get_req_header(conn, "authorization"))

    {status, payload} =
      Agent.get_and_update(store, fn state ->
        request = %{editor: actor, entry: state.entry.id, version: String.to_integer(version)}
        recorded = %{state | attempts: state.attempts ++ [request]}

        cond do
          actor != @editor ->
            {{403, %{"error" => "editor required"}}, recorded}

          request.version != state.entry.version ->
            {{409, %{"error" => "version mismatch"}}, recorded}

          true ->
            published = Map.put(request, :title, state.entry.title)
            next = %{recorded | published: recorded.published ++ [published]}
            {{200, published}, update_in(next.entry.version, &(&1 + 1))}
        end
      end)

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(payload))
  end

  def call(conn, _store), do: send_resp(conn, 404, "")

  defp actor(["Bearer lab-editor-token"]), do: @editor
  defp actor(_headers), do: nil
end
