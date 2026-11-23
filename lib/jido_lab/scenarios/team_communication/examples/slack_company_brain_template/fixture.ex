defmodule Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.Fixture do
  alias Jido.Chat
  alias Jido.Connect.{Connection, Context, CredentialLease, Error}

  def observe(run) do
    key = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-release-#{key}")

    with :ok <- File.mkdir(root) do
      try do
        {:ok, journal} = Agent.start_link(fn -> %{calls: [], revoked: false} end, name: name(key))

        try do
          run.(key, root)
        after
          Agent.stop(journal)
        end
      after
        File.rm_rf(root)
      end
    end
  end

  def revoke(key), do: Agent.update(name(key), &%{&1 | revoked: true})
  def calls(key), do: Agent.get(name(key), &Enum.reverse(&1.calls))

  def slack(key) do
    Chat.Client.new!(Chat.Slack.Adapter,
      id: "lab-release-brief",
      credentials: %{bot_token: key},
      transport: __MODULE__
    )
  end

  def request(actor, room, thread) do
    %{
      "type" => "event_callback",
      "event_id" => "Ev#{actor}",
      "event" => %{
        "type" => "message",
        "channel" => room,
        "user" => actor,
        "ts" => "1700000000.000002",
        "thread_ts" => thread,
        "text" => "schedule the weekly release brief"
      }
    }
  end

  def options(key, service, actor) do
    {provider, owner_type, scope, client_field} =
      case service do
        :docs ->
          {:google, :app_user, "https://www.googleapis.com/auth/documents.readonly",
           :google_docs_client}

        :github ->
          {:github, :user, "repo", :github_client}
      end

    connection =
      Connection.new!(%{
        id: "lab-release-#{service}-#{actor}",
        provider: provider,
        profile: :user,
        tenant_id: "lab",
        owner_type: owner_type,
        owner_id: actor,
        status: :connected,
        scopes: [scope]
      })

    context =
      Context.new!(%{tenant_id: "lab", actor: %{type: :user, id: actor}, connection: connection})

    lease =
      CredentialLease.from_connection!(
        connection,
        %{client_field => __MODULE__, access_token: key <> ":" <> actor},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def list_issues("example/lab", "open", token) do
    [key, actor] = String.split(token, ":", parts: 2)
    :ok = report(key, %{operation: "GitHub issues", actor: actor})

    {:ok,
     [
       %{
         number: 43,
         title: "Prepare release",
         url: "https://github.test/example/lab/issues/43",
         state: "open"
       }
     ]}
  end

  def get_document(%{document_id: id}, token) do
    [key, actor] = String.split(token, ":", parts: 2)
    revoked = Agent.get(name(key), & &1.revoked)
    granted = id == "public-release" or (actor == "U1" and not revoked)
    :ok = report(key, %{operation: "Docs read", actor: actor, id: id, granted: granted})

    case {id, granted} do
      {"public-release", true} ->
        {:ok, %{document_id: id, revision_id: "public-rev-3", release_date: "2026-12-01"}}

      {"private-draft", true} ->
        {:ok, %{document_id: id, revision_id: "private-rev-9", release_date: "2026-12-31"}}

      {"private-draft", false} ->
        {:error,
         Error.provider("Access to the draft was revoked", reason: :access_denied, status: 403)}
    end
  end

  def send_message(key, room, text, opts) do
    :ok =
      report(key, %{operation: "Slack post", room: room, thread: opts[:thread_ts], text: text})

    {:ok, %{"channel" => room, "ts" => "1700000000.000003", "text" => text, "user" => "B1"}}
  end

  defp report(key, call),
    do: Agent.update(name(key), &update_in(&1.calls, fn calls -> [call | calls] end))

  defp name(key), do: {:global, {__MODULE__, key}}
end
