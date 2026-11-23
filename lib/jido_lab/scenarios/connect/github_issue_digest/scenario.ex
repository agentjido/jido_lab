defmodule Jido.Lab.GitHubIssueDigest do
  use Jido.Lab.Scenario

  alias Jido.Connect
  alias Jido.Connect.{Connection, Context, CredentialLease, GitHub}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.GitHubIssueDigest.Fixture

  defmodule Agent do
    use Jido.Agent, name: "lab_github_issue_digest"

    routes do
      signal_source("/lab/github-issue-digest")

      route "lab.github_issue_digest.read", as: :read do
        action input,
          schema: Jido.Joi.object(%{repo: Jido.Joi.string(), state: Jido.Joi.string()}),
          context: context do
          Jido.Lab.GitHubIssueDigest.read(context.fixture, context.scopes, input)
        end

        state(:unchanged)
        reply("lab.github_issue_digest.read", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "github-issue-digest",
      primary_agent: %{
        module: Jido.Lab.GitHubIssueDigest.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "List and cite GitHub issues through a scoped Connect connection.",
      packages: ~w(jido jido_connect jido_connect_github),
      fixture: "GitHub client fixture with two issues and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Read open issues and check a connection without scope", &prove/1}]

  def exercise(scopes) do
    Fixture.observe(fn fixture ->
      Runtime.with_agent(Agent, fn agent ->
        signal = Agent.read_signal!(%{repo: "example/lab", state: "open"})
        context = %{fixture: fixture, scopes: scopes}

        case Jido.AgentServer.call(agent, signal, context: context) do
          {:ok, %{status: :committed, reply: %{data: %{issues: issues}}}} -> {:ok, issues}
          {:ok, %{status: :failed, error: reason}} -> {:error, reason}
          {:error, _} = error -> error
        end
      end)
    end)
  end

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

  defp prove(state) do
    with {{:ok, issues}, 1} <- exercise(["repo"]),
         {{:error, %{details: %{reason: :missing_scopes}}}, 0} <- exercise([]),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the digest cites both issues and a rejected connection made no calls.",
             %{issues: issues, rejected_provider_calls: 0},
             "Both open issues have links. The rejected connection made no provider calls."
           ) do
      digest = Enum.map_join(issues, "\n", &"##{&1.number} #{&1.title} (#{&1.url})")

      {:ok, state,
       [
         {"Issue digest", digest},
         {"Rejected provider calls", "0"},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_github_digest_result, other}}
    end
  end
end
