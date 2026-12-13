defmodule Jido.Lab.EveTemplates.EveCodingAgentTemplate do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../issue_request.ex",
      "../../harness/acp_fixture.ex",
      "../../harness/fixture_acp.exs"
    ]

  alias Jido.Lab.Journeys.SoftwareDelivery.Agent

  alias Jidoka.UI
  alias Jido.Harness.{Event, Session}
  alias Jido.Lab.{ACPFixture, ScriptedReview}
  alias Jido.Lab.EveTemplates.EveCodingAgentTemplate.Fixture
  alias Jidoka.UI.{SurfaceCatalog.Basic, Renderer.Text, Surface}

  import ACPFixture, only: [git: 2]

  @branch "lab/issue-44"
  @timeout 5_000

  @impl true
  def definition do
    %{
      id: "eve-coding-agent-template",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "jido.chat.message.received")
      },
      summary:
        "Start a coding session from Slack and tie the diff and passing test to one commit.",
      packages:
        ~w(jido jido_chat jido_connect jido_connect_github jido_harness jido_realm jidoka_ui),
      fixture:
        "Local Slack and GitHub fixtures, disposable checkout, fake ACP, and scripted review",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-coding-agent-template"
    }
  end

  @impl true
  def steps, do: [{"Resolve the issue, run Harness, and render the commit evidence", &prove/1}]

  def exercise do
    ACPFixture.with_executable(fn root, executable ->
      checkout = Path.join(root, "assigned")
      sibling = Path.join(root, "sibling")

      Agent.with_fixture(fn agent ->
        with {:ok, base} <- Fixture.prepare(checkout),
             {:ok, _} <- Fixture.prepare(sibling),
             {:ok, sibling_before} <- Fixture.git_state(sibling),
             {_failure, 1} <- Fixture.check_readme(checkout),
             {:error, %{details: %{reason: :issue_unavailable}}} <- request(agent, 99),
             {:ok, %{number: 44, thread: thread}} <- request(agent, 44),
             {:ok, result} <- code_and_verify(checkout, executable, base),
             {:ok, ^sibling_before} <- Fixture.git_state(sibling),
             {:ok, view} <- render(Jido.AgentServer.snapshot(agent), result) do
          {:ok, Map.merge(result, %{view: view, thread: thread, sibling: sibling_before})}
        else
          other -> {:error, {:unexpected_slack_coding_flow, other}}
        end
      end)
    end)
  end

  defp request(agent, number) do
    with {:ok, %{signals: [message]}} <- Fixture.slack(number) do
      case Jido.AgentServer.call(agent, message) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end
  end

  defp code_and_verify(checkout, executable, base) do
    with {:ok, _} <- git(checkout, ["switch", "--quiet", "-c", @branch, base]),
         {:ok, provider_diff} <- run_session(checkout, executable),
         {:ok, _} <- Fixture.commit(checkout, "Add setup instructions"),
         {:ok, %{head: commit}} <- Fixture.git_state(checkout),
         {:ok, branch} <- git(checkout, ["branch", "--show-current"]),
         @branch <- String.trim(branch),
         {:ok, names} <- git(checkout, ["diff", "--name-only", base, commit]),
         true <- names == "README.md\n",
         {:ok, diff} <- git(checkout, ["diff", base, commit, "--", "README.md"]),
         true <- String.contains?(diff, "+Setup instructions added."),
         true <- String.contains?(provider_diff, "+Setup instructions added."),
         {tests, 0} <- Fixture.check_readme(checkout),
         {:ok, %{head: ^commit}} <- Fixture.git_state(checkout) do
      {:ok, %{branch: @branch, base: base, commit: commit, diff: diff, tests: String.trim(tests)}}
    end
  end

  defp run_session(path, executable) do
    request = %{
      cwd: path,
      acp_path: executable,
      session_idle_timeout_ms: @timeout,
      turn_runtime_timeout_ms: @timeout
    }

    with {:ok, session} <- Session.start(:opencode, request, owner: self()) do
      try do
        with {:ok, events} <- Session.stream(session, poll_interval_ms: 20),
             %Event{type: :session_ready} <- Enum.find(events, &(&1.type == :session_ready)),
             {:ok, turn} <- Session.send_message(session, "patch"),
             {:ok, %{status: :completed, text: diff}} <- Session.await(session, turn, @timeout) do
          {:ok, diff}
        end
      after
        Session.close(session)
        Session.prune(session)
      end
    end
  end

  defp render(snapshot, result) do
    view =
      UI.define!(%{
        name: "coding-commit",
        catalog: Basic.catalog().id,
        root: "evidence",
        nodes: %{
          "evidence" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}}
        }
      })

    entries = [
      %{"label" => "Branch", "value" => result.branch},
      %{"label" => "Base commit", "value" => result.base},
      %{"label" => "Diff commit", "value" => result.commit},
      %{"label" => "Diff", "value" => result.diff},
      %{"label" => "Test commit", "value" => result.commit},
      %{"label" => "Test result", "value" => result.tests}
    ]

    with {:ok, projection} <- UI.project(view, %{"entries" => entries}),
         {:ok, region} <-
           UI.instantiate(projection,
             id: "coding-commit",
             owner: snapshot.agent_address,
             revision: snapshot.agent_revision
           ),
         {:ok, surface} <- Surface.compose("coding-commit", region) do
      Text.render(surface)
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the branch, diff, and test output refer to the same committed checkout.",
             result,
             "One commit contains the displayed diff and passed its fixture test."
           ) do
      {:ok, state,
       [
         {"Slack thread", result.thread},
         {"Commit evidence", result.view},
         {"Scripted model review", review}
       ]}
    end
  end
end
