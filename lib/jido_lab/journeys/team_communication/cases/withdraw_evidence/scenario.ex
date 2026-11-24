defmodule Jido.Lab.Journeys.TeamCommunication.WithdrawEvidence do
  alias Jido.{AgentServer, Chat, Memory, Signal, UI}
  alias Jido.Lab.{ConnectFixture, Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.TeamCommunication.{Agent, Evidence, Grant, MemoryStore}
  alias Jido.Lab.Scenario.Step
  alias Jido.Memory.Store.ETS
  alias Jido.Realm.Host
  alias Jido.UI.Catalog.Basic

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../evidence.ex", "../../memory.ex", "../../record.ex"],
    definition: %{
      id: "withdraw-remembered-evidence",
      summary:
        "Revoke a source while a conversation agent is offline and resume with current evidence.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_chat jido_memory ash_jido jido_connect jido_realm jido_ui),
      fixture: "Two Telegram conversations and a GitHub source on the second result page",
      fields: [],
      trace: true
    }

  @index "conversation.evidence.index"
  @read "conversation.evidence.read"
  @old %{title: "Old dispatch instructions", url: "https://example.invalid/instructions/1"}
  @current %{
    title: "Current dispatch instructions",
    url: "https://example.invalid/instructions/2"
  }
  @old_entry Map.put(@old, :issue_number, 17)
  @current_entry Map.put(@current, :issue_number, 17)
  @empty "No current evidence is available."

  @impl true
  def setup(_params) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-evidence-" <> id)

    with :ok <- File.mkdir(root),
         {:ok, realm} <- Host.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: root]) do
      start(%{id: id, root: root, realm: realm})
    else
      error ->
        File.rm_rf(root)
        error
    end
  end

  defp start(state) do
    with {:ok, _} <- Grant.start(state.id, Path.join(state.root, "grants.sqlite")),
         :ok <- seed_grants(state),
         {:ok, agent} <- start_agent(state.id, "42"),
         {:ok, control} <- start_agent(state.id, "43") do
      {:ok, Map.merge(state, %{agent: agent, control: control})}
    else
      error ->
        close(state)
        error
    end
  end

  defp seed_grants(state) do
    SQLite.in_run(state.id, fn ->
      with {:ok, _} <- Ash.create(Grant, %{id: "42", active: true}),
           {:ok, _} <- Ash.create(Grant, %{id: "43", active: true}),
           do: :ok
    end)
  end

  defp start_agent(id, room),
    do: Runtime.start_agent(Agent, id: id <> "/" <> room, state: %{run: id, room: room})

  @impl true
  def close(state) do
    for room <- ["42", "43"] do
      Runtime.stop_agent(state.id <> "/" <> room)
      MemoryStore.delete(state.id, room)
    end

    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    Host.close(state.realm)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      %Step{
        label: "Index the authorized source",
        signal: {@index, %{}},
        call_options: &options(&1, @old),
        observe: &indexed/2
      },
      {"Open the original conversation view", &original_view/1},
      {"Stop the conversation agent and revoke its grant", &revoke/1},
      {"Index the current source for the second conversation", &refresh_control/1},
      {"Restart the conversation and replay the same question", &resume/1},
      %Step{
        label: "Reject access to the stale Realm copy",
        signal: {@read, %{}},
        call_options: &[context: %{realm: &1.realm}],
        observe: fn _, _ -> {:error, :revoked_grant_accepted} end,
        observe_error: &blocked/2
      }
    ]
  end

  defp options(state, record) do
    source = %{
      repo: "lab/dispatch",
      number: 17,
      options: ConnectFixture.github_options("dispatch-source"),
      transport: [plug: &source_request(&1, record)]
    }

    [context: %{source: source, realm: state.realm}]
  end

  defp indexed(state, @old) do
    with {:ok, [%{value: @old_entry, source_signal_id: signal_id}]} <- room_memory(state, "42"),
         true <- is_binary(signal_id),
         {:ok, bytes} <- Host.read(state.realm, Evidence.path("42")),
         {:ok, %{"title" => "Old dispatch instructions"}} <- Jason.decode(bytes) do
      {:ok, state,
       [{"Memory source issue", @old_entry.issue_number}, {"Realm digest", digest(bytes)}]}
    end
  end

  defp original_view(state) do
    Telegram.with_delivery_ids(fn left, _right ->
      with {:ok, question} <- question(state.agent, left, 42),
           {:ok, %{inputs: [@old], text: text}} <- ask(state.agent, question),
           {:ok, completion} <- observe_reply(state.agent, question, text),
           {:ok, %{data: %{"answer" => ^text}}} <- project(text),
           true <- String.contains?(text, @old.url) do
        {:ok, Map.merge(state, %{question: question, batch: div(left, 10)}),
         [
           {"Input signal", question.type},
           {"Original view", text},
           {"Granted memory fields", Map.keys(@old) |> Enum.sort()},
           {"Original completion signal", completion}
         ]}
      end
    end)
  end

  defp revoke(state) do
    with :ok <- Runtime.stop_agent(state.agent),
         false <- Process.alive?(state.agent),
         :ok <- set_revoked(state),
         {:ok, [%{value: @old_entry}]} <- room_memory(state, "42") do
      {:ok, state, [{"Grant active", false}, {"Stale entries awaiting cleanup", 1}]}
    end
  end

  defp set_revoked(state) do
    SQLite.in_run(state.id, fn ->
      with {:ok, grant} <- Ash.get(Grant, "42"),
           {:ok, %{active: false}} <- Ash.update(grant, %{active: false}),
           do: :ok
    end)
  end

  defp refresh_control(state) do
    signal = Signal.new!(@index, %{}, source: "/lab/conversation")

    with {:ok, @current} <- Runtime.call(state.control, signal, options(state, @current)),
         {:ok, [%{value: @current_entry}]} <- room_memory(state, "43"),
         {:ok, [%{value: @old_entry}]} <- room_memory(state, "42") do
      {:ok, state, [{"Input signal", signal.type}, {"Current source", @current.url}]}
    end
  end

  defp resume(state) do
    registration = {Telegram, state.batch}
    :yes = :global.register_name(registration, self())

    try do
      with {:ok, agent} <- start_agent(state.id, "42"),
           {:ok, control_question} <- question(state.control, state.batch * 10 + 2, 43),
           {:ok, %{recall_count: 0, inputs: [], text: @empty}} <- ask(agent, state.question),
           {:ok, replay_completion} <- observe_reply(agent, state.question, @empty),
           {:ok, %{recall_count: 1, inputs: [@current], text: text}} <-
             ask(state.control, control_question),
           {:ok, control_completion} <- observe_reply(state.control, control_question, text),
           {:ok, %{data: %{"answer" => @empty}}} <- project(@empty),
           {:ok, %{data: %{"answer" => ^text}}} <- project(text),
           true <- String.contains?(text, @current.url),
           false <- String.contains?(text, @old.url) do
        {:ok, %{state | agent: agent},
         [
           {"Input signal", state.question.type},
           {"Replayed signal ID", state.question.id},
           {"Revoked recall count", 0},
           {"Response inputs", []},
           {"Rebuilt view", @empty},
           {"Current view", text},
           {"Replay completion signal", replay_completion},
           {"Control completion signal", control_completion},
           {"Chat replies", 2}
         ]}
      end
    after
      :global.unregister_name(registration)
    end
  end

  defp observe_reply(agent, question, text) do
    %{"room_id" => room, "message_id" => id} = question.data
    message_id = String.to_integer(id)
    request = question.data["item_id"] <> ":answer"

    receive do
      {Telegram, ^message_id,
       %{"chat_id" => ^room, "text" => ^text, "reply_parameters" => %{"message_id" => ^id}}} ->
        await_delivery(agent, request, %{room: room, id: "900"}, 100)
    after
      1_000 -> {:error, :missing_reply}
    end
  end

  defp await_delivery(_agent, _request, _receipt, 0), do: {:error, :missing_chat_completion}

  defp await_delivery(agent, request, receipt, attempts) do
    case Memory.recall(AgentServer.snapshot(agent).agent, :deliveries) do
      {:ok, [%{key: ^request, value: ^receipt, source_signal_id: signal_id}]} ->
        {:ok, signal_id}

      {:ok, _} ->
        Process.sleep(10)
        await_delivery(agent, request, receipt, attempts - 1)

      {:error, _} = error ->
        error
    end
  end

  defp blocked(state, %{details: %{reason: :evidence_grant_revoked}}) do
    with {:ok, bytes} <- Host.read(state.realm, Evidence.path("42")),
         true <- String.contains?(bytes, @old.url) do
      {:ok, state, [{"Granted", false}, {"Stale copy still present", true}]}
    end
  end

  defp blocked(_state, error), do: {:error, error}

  defp room_memory(state, room),
    do: ETS.recall(MemoryStore.binding(state.id, room), :evidence, %{}, 10, %{})

  defp question(agent, id, room) do
    update = Telegram.update(id, room, "What are the current instructions?")

    with {:ok, %{signals: [signal]}} <- Chat.normalize(client(agent), update),
         do: {:ok, signal}
  end

  defp ask(agent, signal), do: Chat.Plugin.ingest(agent, :questions, signal) |> Runtime.reply()

  defp client(agent),
    do: Enum.find(Chat.Plugin.connections(agent), &(&1.name == :questions)).client

  defp digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)

  defp project(text) do
    definition =
      UI.define!(
        %{
          name: "conversation",
          catalog: Basic.catalog().id,
          root: "answer",
          nodes: %{"answer" => %{component: "text", props: %{"text" => text}}}
        },
        catalog: Basic
      )

    UI.project(definition, %{"answer" => text})
  end

  defp source_request(
         %Plug.Conn{method: "GET", request_path: "/repos/lab/dispatch/issues"} = conn,
         record
       ) do
    conn = Plug.Conn.fetch_query_params(conn)

    response =
      case conn.query_params["page"] do
        "1" ->
          for number <- 18..117 do
            %{
              number: number,
              title: "Different issue",
              html_url: "https://example.invalid/issues/#{number}",
              state: "open"
            }
          end

        "2" ->
          [%{number: 17, title: record.title, html_url: record.url, state: "open"}]
      end

    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(200, Jason.encode!(response))
  end
end
