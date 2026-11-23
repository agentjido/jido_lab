defmodule Jido.Lab.EveTemplates.KodyEveTemplate.Fixture do
  alias Jido.Connect.{Connection, Context, CredentialLease}
  alias Jido.Connect.GitHub.Webhook

  @secret "lab-maintainer-webhook-fixture"
  @repo "example/maintainer"
  @roles %{
    {@repo, "maintainer"} => :maintain,
    {"example/other", "other"} => :admin
  }
  @issues [
    %{number: 41, title: "Repair the importer", state: "open"},
    %{number: 42, title: "Restore the draft", state: "closed"},
    %{number: 43, title: "Clarify the runbook", state: "open"}
  ]

  def observe(run) do
    key = Jido.Id.uuid7()
    {:ok, journal} = Agent.start_link(fn -> [] end, name: name(key))

    try do
      run.(key)
    after
      Agent.stop(journal)
    end
  end

  def events(key), do: Agent.get(name(key), &Enum.reverse/1)

  def send_digest(key, due, body) do
    record(key, {:email, "maintainers@example.test", due, body})
  end

  def role(key, repo, actor) do
    :ok = record(key, {:role, repo, actor})

    case actor do
      "unavailable" -> {:error, :provider_unavailable}
      _ -> {:ok, Map.get(@roles, {repo, actor}, :none)}
    end
  end

  def options(key, actor) do
    connection =
      Connection.new!(%{
        id: "lab-maintainer-#{actor}",
        provider: :github,
        profile: :user,
        tenant_id: "lab",
        owner_type: :user,
        owner_id: actor,
        status: :connected,
        scopes: ["repo"]
      })

    context =
      Context.new!(%{tenant_id: "lab", actor: %{id: actor, type: :user}, connection: connection})

    lease =
      CredentialLease.from_connection!(
        connection,
        %{access_token: key <> ":" <> actor, github_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def comment(actor, id) do
    body =
      Jason.encode!(%{
        action: "created",
        repository: %{full_name: @repo, private: true},
        issue: %{number: 41},
        sender: %{login: actor},
        comment: %{
          id: id,
          body: "@Kody Which issues are open?",
          user: %{login: actor},
          author_association: "MEMBER"
        }
      })

    signature = :crypto.mac(:hmac, :sha256, @secret, body) |> Base.encode16(case: :lower)

    with {:ok, %{normalized_signal: %{} = signal}} <-
           Webhook.verify_delivery(
             body,
             %{
               "x-github-delivery" => "kody-comment-#{id}",
               "x-github-event" => "issue_comment",
               "x-hub-signature-256" => "sha256=" <> signature
             },
             @secret
           ) do
      {:ok, signal}
    end
  end

  def list_issues(@repo, state, token) do
    [key, actor] = String.split(token, ":", parts: 2)
    :ok = record(key, {:list, actor, @repo, state})

    issues =
      @issues
      |> Enum.filter(&(&1.state == state))
      |> Enum.map(&Map.put(&1, :url, "https://github.test/#{@repo}/issues/#{&1.number}"))

    {:ok, issues}
  end

  def create_issue_comment(@repo, number, body, token) do
    [key, actor] = String.split(token, ":", parts: 2)
    :ok = record(key, {:comment, actor, @repo, number, body})

    {:ok,
     %{id: 91, url: "https://github.test/#{@repo}/issues/#{number}#issuecomment-91", body: body}}
  end

  defp record(key, event), do: Agent.update(name(key), &[event | &1])
  defp name(key), do: {:global, {__MODULE__, key}}
end
