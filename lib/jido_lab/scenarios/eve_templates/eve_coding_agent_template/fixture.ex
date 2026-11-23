defmodule Jido.Lab.EveTemplates.EveCodingAgentTemplate.Fixture do
  alias Jido.Chat
  alias Jido.Connect.{Connection, Context, CredentialLease}
  alias Jido.Lab.ACPFixture
  alias Jido.Realm.Host, as: Realm

  import ACPFixture, only: [git: 2]

  @test_script """
  unless String.contains?(File.read!("README.md"), "Setup instructions added."),
    do: System.halt(1)

  IO.puts("Setup instructions present")
  """

  def prepare(path) do
    with :ok <- File.mkdir(path),
         {:ok, realm} <- Realm.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: path]) do
      try do
        with :ok <- Realm.write(realm, "/README.md", "# Project\n"),
             :ok <- Realm.write(realm, "/check_readme.exs", @test_script),
             {:ok, _} <- git(path, ["init", "--quiet", "--initial-branch=main"]),
             {:ok, _} <- commit(path, "Seed"),
             {:ok, head} <- git(path, ["rev-parse", "HEAD"]) do
          {:ok, String.trim(head)}
        end
      after
        Realm.close(realm)
      end
    end
  end

  def commit(path, message) do
    with {:ok, _} <- git(path, ["add", "README.md", "check_readme.exs"]),
         do: git(path, ["commit", "--quiet", "-m", message])
  end

  def git_state(path) do
    with {:ok, head} <- git(path, ["rev-parse", "HEAD"]),
         {:ok, ""} <- git(path, ["status", "--porcelain", "--untracked-files=all"]),
         {:ok, bytes} <- File.read(Path.join(path, "README.md")) do
      {:ok, %{head: String.trim(head), digest: Base.encode16(:crypto.hash(:sha256, bytes))}}
    end
  end

  def check_readme(path), do: ACPFixture.elixir(path, ["check_readme.exs"])

  def slack(issue_number) do
    client =
      Chat.Client.new!(Chat.Slack.Adapter,
        id: "lab-coding-thread",
        credentials: %{bot_token: "fixture"},
        config: [bot_user_id: "B1"]
      )

    payload = %{
      "type" => "event_callback",
      "event_id" => "Ev#{issue_number}",
      "event" => %{
        "type" => "message",
        "channel" => "C1",
        "user" => "U1",
        "ts" => "1700000000.000002",
        "thread_ts" => "1700000000.000001",
        "text" => "<@B1> fix example/lab##{issue_number}"
      }
    }

    Chat.normalize(client, payload)
  end

  def github do
    connection =
      Connection.new!(%{
        id: "lab-coding-github",
        provider: :github,
        profile: :user,
        tenant_id: "lab",
        owner_type: :user,
        owner_id: "U1",
        status: :connected,
        scopes: ["repo"]
      })

    context =
      Context.new!(%{tenant_id: "lab", actor: %{type: :user, id: "U1"}, connection: connection})

    lease =
      CredentialLease.from_connection!(
        connection,
        %{access_token: "fixture", github_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def list_issues("example/lab", "open", "fixture") do
    {:ok,
     [
       %{
         number: 44,
         title: "Add setup instructions",
         url: "https://github.test/example/lab/issues/44",
         state: "open"
       }
     ]}
  end
end
