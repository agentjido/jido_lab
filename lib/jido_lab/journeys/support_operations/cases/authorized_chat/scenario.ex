defmodule Jido.Lab.Journeys.SupportOperations.AuthorizedChat do
  alias Jido.Chat
  alias Jido.Lab.{Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.SupportOperations.{Agent, CaseRecord, GitHubFixture}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../case_record.ex",
      "../../identity.ex",
      "../../escalation.ex",
      "../../github_fixture.ex"
    ],
    definition: %{
      id: "escalate-authorized-chat",
      summary: "Link one issue to an authorized case and replay the Chat delivery.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_chat ash_jido jido_connect),
      fixture: "Two Telegram identities, one SQLite case, and a GitHub issue fixture",
      fields: [],
      trace: true
    }

  @owner "main/42"
  @publish "support.case.publish_requested"

  @case_id "T-28"

  @impl true
  def setup(_params) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-chat-case-" <> id)
    state = %{id: id, root: root}

    with :ok <- File.mkdir(root),
         {:ok, _} <- CaseRecord.start(id, Path.join(root, "case.sqlite")),
         {:ok, _} <- GitHubFixture.start(id),
         {:ok, _} <- open_case(id, "T-17", "Network support"),
         {:ok, _} <- open_case(id, @case_id, "Printer support"),
         {:ok, agent} <- start_agent(state),
         {:ok, request} <- normalize(agent, :support, 42),
         {:ok, unauthorized} <- normalize(agent, :other, 43) do
      {:ok,
       Map.merge(state, %{
         agent: agent,
         request: request,
         unauthorized: unauthorized,
         github: GitHubFixture.github(id)
       })}
    else
      error ->
        close(state)
        error
    end
  end

  defp open_case(id, case_id, subject) do
    SQLite.in_run(id, fn ->
      Ash.create(
        CaseRecord,
        %{
          id: case_id,
          owner: @owner,
          subject: subject,
          approval_required: false
        },
        authorize?: false
      )
    end)
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    if journal = GenServer.whereis(GitHubFixture.name(state.id)), do: Elixir.Agent.stop(journal)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      {"Reject the other Telegram account", &reject/1},
      {"Admit the owner's escalation request", &admit(&1, 0)},
      %Step{
        label: "Create and link the issue",
        signal: {@publish, &payload/1},
        call_options: &options/1,
        observe: &linked(&1, &2, false)
      },
      {"Restart the agent and replay the Chat delivery", &replay/1},
      %Step{
        label: "Reject another repository for the linked issue",
        signal: {@publish, &payload/1},
        call_options: &options(%{&1 | github: %{&1.github | repo: "lab/other"}}),
        observe: fn _, _ -> {:error, :support_repository_was_substituted} end,
        observe_error: &wrong_issue_repository/2
      },
      %Step{
        label: "Return the existing issue",
        signal: {@publish, &payload/1},
        call_options: &options/1,
        observe: &linked(&1, &2, true)
      }
    ]
  end

  defp reject(state) do
    with {:error, %{details: %{reason: :support_case_not_visible}}} <-
           ingest(state, :other, state.unauthorized),
         {:ok, %{requested_by: nil, issue: nil}} <- record(state),
         [] <- GitHubFixture.issues(state.id) do
      {:ok, state, [{"Input signal", state.unauthorized.type}, {"Provider issues", 0}]}
    end
  end

  defp admit(state, count) do
    with {:ok, %{id: id, revision: 1}} <- ingest(state, :support, state.request),
         {:ok, %{id: ^id, requested_by: @owner}} <- record(state),
         ^count <- length(GitHubFixture.issues(state.id)) do
      {:ok, Map.put(state, :case, id),
       [{"Input signal", state.request.type}, {"Authorized case", id}, {"Provider issues", count}]}
    end
  end

  defp replay(state) do
    with :ok <- Runtime.stop_agent(state.agent),
         false <- Process.alive?(state.agent),
         {:ok, agent} <- start_agent(state) do
      admit(%{state | agent: agent}, 1)
    end
  end

  defp wrong_issue_repository(state, %{details: %{reason: :support_issue_target_changed}}) do
    with {:ok, %{issue: 73, issue_repo: "lab/support"}} <- record(state),
         [_] <- GitHubFixture.issues(state.id) do
      {:ok, state, [{"Linked repository", "lab/support"}, {"Provider issues", 1}]}
    end
  end

  defp wrong_issue_repository(_state, error), do: {:error, error}

  defp linked(state, %{id: id, issue: 73, replay: replay}, replay) do
    with true <- id == state.case,
         {:ok, %{id: ^id, issue: 73}} <- record(state),
         {:ok, %{requested_by: nil, issue: nil}} <- record(state, "T-17"),
         [
           %{
             title: "Printer support",
             fields: %{"case" => ^id, "owner" => @owner, "revision" => 1}
           }
         ] <-
           GitHubFixture.issues(state.id) do
      {:ok, state, [{"Case", id}, {"Linked issue", 73}, {"Provider issues", 1}]}
    end
  end

  defp record(state, id \\ @case_id) do
    SQLite.in_run(state.id, fn ->
      Ash.get(CaseRecord, id, authorize?: false)
    end)
  end

  defp normalize(agent, name, room) do
    %{client: client} = Enum.find(Chat.Plugin.connections(agent), &(&1.name == name))
    update = Telegram.update(room, room, "Escalate this case", sender: 42)

    with {:ok, %{signals: [signal]}} <- Chat.normalize(client, update),
         do: {:ok, signal}
  end

  defp ingest(state, name, signal),
    do: Chat.Plugin.ingest(state.agent, name, signal) |> Runtime.reply()

  defp start_agent(state),
    do: Runtime.start_agent(Agent, id: state.id, state: %{run: state.id, case_id: @case_id})

  defp payload(state), do: %{id: state.case}
  defp options(state), do: [context: %{actor: %{id: @owner}, github: state.github}]
end
