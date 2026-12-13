defmodule Jido.Lab.Journeys.SupportOperations.TransferCase do
  alias Jido.{AgentServer, Chat}
  alias Jido.Lab.{ApprovalPanel, Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.SupportOperations.{Agent, CaseRecord, Escalation, GitHubFixture}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Host

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../escalation.ex",
      "../../case_record.ex",
      "../../identity.ex",
      "../../github_fixture.ex"
    ],
    definition: %{
      id: "escalate-transferred-case",
      summary:
        "Transfer a case, reject old and cross-tenant requests, and escalate the new owner's evidence.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_chat ash_jido jido_realm jidoka_ui jido_connect),
      fixture: "Two Telegram accounts, a local Realm, and a GitHub issue fixture",
      fields: [],
      trace: true
    }

  @approve "support.case.approve"
  @evidence "support.case.evidence"
  @old "main/42"
  @new "main/43"
  @other "other/42"
  @old_note "Initial report."
  @new_note "Current report for the new owner."

  @case_id "T-17"

  @impl true
  def setup(_params, opts \\ []) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-support-" <> id)

    with :ok <- File.mkdir(root),
         {:ok, realm} <- Host.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: root]) do
      start(%{id: id, root: root, realm: realm}, opts)
    else
      error ->
        File.rm_rf(root)
        error
    end
  end

  defp start(state, opts) do
    agent_state = Map.merge(Map.new(opts), %{run: state.id, case_id: @case_id})

    with {:ok, _} <- CaseRecord.start(state.id, Path.join(state.root, "support.sqlite")),
         {:ok, _} <- GitHubFixture.start(state.id),
         {:ok, _} <-
           SQLite.in_run(state.id, fn ->
             Ash.create(
               CaseRecord,
               %{id: @case_id, owner: @old, subject: "Support escalation"},
               authorize?: false
             )
           end),
         :ok <- Host.write(state.realm, Escalation.path(@case_id, 1), @old_note),
         {:ok, agent} <-
           Runtime.start_agent(Agent, id: state.id, state: agent_state) do
      services = %{github: GitHubFixture.github(state.id), realm: state.realm}
      {:ok, Map.merge(state, %{agent: agent, services: services})}
    else
      error ->
        close(state)
        error
    end
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    if journal = GenServer.whereis(GitHubFixture.name(state.id)), do: Elixir.Agent.stop(journal)
    Host.close(state.realm)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      {"Admit the original owner's Chat request", &request_old/1},
      %Step{
        label: "Open the original approval view",
        signal: {@evidence, %{}},
        call_options: &options(&1, @old),
        observe: &opened(&1, &2, @old, @old_note, 1)
      },
      {"Transfer ownership and revise the evidence", &transfer/1},
      %Step{
        label: "Reject the original owner's UI approval",
        signal: {@approve, & &1.approval},
        call_options: &options(&1, @old),
        observe: fn _, _ -> {:error, :old_owner_was_approved} end,
        observe_error: &denied/2
      },
      {"Replay the original Chat delivery", &replay_old/1},
      {"Try the same external sender ID from another tenant", &other_tenant/1},
      %Step{
        label: "Reject a cross-tenant attachment request",
        signal: {@evidence, %{}},
        call_options: &options(&1, @other),
        observe: fn _, _ -> {:error, :attachment_disclosed} end,
        observe_error: &denied/2
      },
      {"Admit the new owner's Chat request", &request_new/1},
      %Step{
        label: "Open the current evidence for the new owner",
        signal: {@evidence, %{}},
        call_options: &options(&1, @new),
        observe: &opened(&1, &2, @new, @new_note, 2)
      },
      %Step{
        label: "Approve the current evidence",
        signal: {@approve, & &1.approval},
        call_options: &options(&1, @new),
        observe: &published(&1, &2, false)
      },
      %Step{
        label: "Replay the current approval",
        signal: {@approve, & &1.approval},
        call_options: &options(&1, @new),
        observe: &published(&1, &2, true)
      }
    ]
  end

  defp options(state, id) do
    [context: %{actor: %{id: id}, realm: state.realm, services: state.services}]
  end

  defp request_old(state) do
    with {:ok, signal} <- message(state, :support, 17, 42, 42),
         {:ok, %{revision: 1, id: id}} <- ingest(state, :support, signal),
         {:ok, %{id: ^id, requested_by: @old}} <- record(state) do
      {:ok, Map.put(state, :old_message, signal), [{"Input signal", signal.type}, {"Case", id}]}
    end
  end

  defp opened(state, %{revision: rev, bytes: note, digest: digest}, owner, note, rev) do
    %{agent_address: address} = AgentServer.snapshot(state.agent)

    with {:ok, ^note} <- Host.read(state.realm, Escalation.path(@case_id, rev)),
         ^digest <- Escalation.digest(note),
         {:ok, %{owner: ^owner, revision: ^rev, evidence: ^digest}} <- record(state),
         {:ok, approval} <-
           ApprovalPanel.signal(address, %{
             id: "case-review",
             label: "Approve support case revision #{rev}",
             event: @approve,
             input: %{"revision" => rev, "digest" => digest},
             revision: rev
           }) do
      {:ok, Map.put(state, :approval, approval),
       [{"Owner", owner}, {"Revision", rev}, {"Evidence digest", digest}]}
    end
  end

  defp transfer(state) do
    with :ok <- Host.write(state.realm, Escalation.path(@case_id, 2), @new_note),
         {:ok, %{owner: @new, revision: 2, requested_by: nil}} <-
           SQLite.in_run(state.id, fn ->
             with {:ok, case_record} <- load_case() do
               Ash.update(
                 case_record,
                 %{owner: @new, revision: 2, requested_by: nil, evidence: nil},
                 authorize?: false
               )
             end
           end) do
      {:ok, state, [{"Owner", @new}, {"Revision", 2}]}
    end
  end

  defp denied(state, %{details: %{reason: :support_case_not_visible}}) do
    with [] <- GitHubFixture.issues(state.id),
         {:ok, %{owner: @new, issue: nil, requested_by: nil}} <- record(state) do
      {:ok, state, [{"Case fields", 0}, {"Attachment bytes", 0}, {"Provider issues", 0}]}
    end
  end

  defp replay_old(state) do
    with {:error, error} <- ingest(state, :support, state.old_message),
         {:ok, _, evidence} <- denied(state, error) do
      {:ok, state, [{"Input signal", state.old_message.type} | evidence]}
    end
  end

  defp other_tenant(state) do
    with {:ok, signal} <- message(state, :other, 18, 43, 42),
         {:error, error} <- ingest(state, :other, signal),
         {:ok, _, evidence} <- denied(state, error) do
      {:ok, state, [{"Input signal", signal.type}, {"External sender", "42"} | evidence]}
    end
  end

  defp request_new(state) do
    with {:ok, signal} <- message(state, :support, 19, 42, 43),
         {:ok, %{revision: 2}} <- ingest(state, :support, signal),
         {:ok, %{requested_by: @new}} <- record(state) do
      {:ok, state, [{"Input signal", signal.type}, {"Requester", @new}]}
    end
  end

  defp published(state, %{id: id, issue: 73, revision: 2, replay: replay}, replay) do
    digest = Escalation.digest(@new_note)

    with {:ok, %{id: ^id, issue: 73, evidence: ^digest}} <- record(state),
         [
           %{
             fields: %{
               "case" => ^id,
               "owner" => @new,
               "revision" => 2,
               "digest" => ^digest,
               "evidence" => @new_note
             }
           }
         ] <- GitHubFixture.issues(state.id) do
      {:ok, state, [{"Case", id}, {"Linked issue", 73}, {"Provider issues", 1}]}
    end
  end

  defp message(state, name, id, room, sender) do
    %{client: client} = Enum.find(Chat.Plugin.connections(state.agent), &(&1.name == name))
    update = Telegram.update(id, room, "Escalate this case", sender: sender)

    with {:ok, %{signals: [signal]}} <- Chat.normalize(client, update),
         do: {:ok, signal}
  end

  defp ingest(state, name, signal),
    do: Chat.Plugin.ingest(state.agent, name, signal) |> Runtime.reply()

  defp record(state), do: SQLite.in_run(state.id, &load_case/0)
  defp load_case, do: Ash.get(CaseRecord, @case_id, authorize?: false)
end
