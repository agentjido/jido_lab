defmodule Jido.Lab.GitHubIssueDigest do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../issue_digest.ex"]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.GitHubIssueDigest.Fixture

  @impl true
  def definition do
    %{
      id: "github-issue-digest",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "lab.github_issue_digest.read")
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
      JourneyAgent.with_fixture(fn agent ->
        signal = JourneyAgent.read_signal!(%{repo: "example/lab", state: "open"})
        context = %{fixture: fixture, scopes: scopes}

        case Jido.AgentServer.call(agent, signal, context: context) do
          {:ok, %{status: :committed, reply: %{data: %{issues: issues}}}} -> {:ok, issues}
          {:ok, %{status: :failed, error: reason}} -> {:error, reason}
          {:error, _} = error -> error
        end
      end)
    end)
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
