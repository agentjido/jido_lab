defmodule Jido.Lab.Journeys.TeamCommunication.WithdrawEvidenceTest do
  use ExUnit.Case, async: true

  alias Jido.{Chat, Signal}
  alias Jido.Lab.{ConnectFixture, Run, Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.TeamCommunication.{Evidence, Grant, MemoryStore}
  alias Jido.Lab.Journeys.TeamCommunication.WithdrawEvidence, as: Scenario
  alias Jido.Memory.Store.ETS
  alias Jido.Signal.Context

  @tag :lab_verification
  test "a held model answer cannot disclose withdrawn evidence and replay uses the current grant" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    held = evidence["Withdraw the grant during inference"]

    assert held["Held model evidence"] == [
             %{
               "title" => "Old dispatch instructions",
               "url" => "https://example.invalid/instructions/1"
             }
           ]

    assert held["Grant active"] == false
    assert held["Held model answer"] =~ "https://example.invalid/instructions/1"
    assert held["Delivered reply"] == "No current evidence is available."
    assert held["Stale entries awaiting cleanup"] == 1

    replay = evidence["Restart the conversation and replay the same question"]
    assert replay["Revoked recall count"] == 0
    assert replay["Revoked model evidence"] == []

    assert replay["Control model evidence"] == [
             %{
               "title" => "Current dispatch instructions",
               "url" => "https://example.invalid/instructions/2"
             }
           ]

    assert replay["Rebuilt view"] == "No current evidence is available."
    assert replay["Current view"] =~ "https://example.invalid/instructions/2"
    assert replay["Chat replies"] == 2

    assert evidence["Index the authorized source"]["Memory source issue"] == 17

    assert evidence["Open the original conversation view"]["Granted memory fields"] == [
             :title,
             :url
           ]

    completions = [
      evidence["Open the original conversation view"]["Original completion signal"],
      held["Completion signal"],
      replay["Replay completion signal"],
      replay["Control completion signal"]
    ]

    assert Enum.all?(completions, &is_binary/1)
    assert Enum.uniq(completions) == completions
    assert evidence["Reject access to the stale Realm copy"]["Granted"] == false
  end

  @tag :lab_verification
  test "a grant withdrawn during provider lookup prevents indexing" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})

    try do
      state = run.state

      plug = fn conn ->
        assert {:ok, %{active: false}} =
                 SQLite.in_run(state.id, fn ->
                   grant = Ash.get!(Grant, "42")
                   Ash.update(grant, %{active: false})
                 end)

        issues = [
          %{
            number: 17,
            title: "Withdrawn source",
            html_url: "https://example.invalid/17",
            state: "open"
          }
        ]

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, Jason.encode!(issues))
      end

      source = %{
        repo: "lab/dispatch",
        number: 17,
        options: ConnectFixture.github_options("dispatch-source"),
        transport: [plug: plug]
      }

      signal = Signal.new!("conversation.evidence.index", %{}, source: "/lab/conversation")

      assert {:error, %{details: %{reason: :evidence_grant_revoked}}} =
               Runtime.call(state.agent, signal, context: %{source: source, realm: state.realm})

      assert {:ok, []} = ETS.recall(MemoryStore.binding(state.id, "42"), :evidence, %{}, 10, %{})
      refute File.exists?(Path.join(state.root, Evidence.path("42")))
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "an incomplete provider listing stops at the evidence read limit" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})

    try do
      state = run.state
      owner = self()

      plug = fn conn ->
        conn = Plug.Conn.fetch_query_params(conn)
        page = String.to_integer(conn.query_params["page"])
        send(owner, {:issue_page, page})

        issues =
          if page < 7 do
            for number <- 18..117 do
              %{number: number, title: "Different issue", state: "open"}
            end
          else
            []
          end

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, Jason.encode!(issues))
      end

      source = %{
        repo: "lab/dispatch",
        number: 17,
        options: ConnectFixture.github_options("dispatch-source"),
        transport: [plug: plug]
      }

      signal = Signal.new!("conversation.evidence.index", %{}, source: "/lab/conversation")

      assert {:error, %{details: %{reason: :evidence_page_limit}}} =
               Runtime.call(state.agent, signal, context: %{source: source, realm: state.realm})

      for page <- 1..5, do: assert_received({:issue_page, ^page})
      refute_received {:issue_page, _}
      assert {:ok, []} = ETS.recall(MemoryStore.binding(state.id, "42"), :evidence, %{}, 10, %{})
      refute File.exists?(Path.join(state.root, Evidence.path("42")))
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "a grant withdrawn after Memory recall prevents delivery of its contents" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})

    try do
      assert %{status: :running, next: 1, state: state} = Run.step(run)
      trace = Jido.Trace.new()
      handler = {__MODULE__, trace.trace_id}

      :ok =
        :telemetry.attach(
          handler,
          [:jido, :action, :stop],
          &__MODULE__.withdraw/4,
          {trace.trace_id, state.id, self()}
        )

      try do
        Telegram.with_delivery_ids(fn id, _ ->
          client =
            Enum.find(Chat.Plugin.connections(state.agent), &(&1.name == :questions)).client

          assert {:ok, %{signals: [question]}} =
                   Chat.normalize(
                     client,
                     Telegram.update(id, 42, "What are the current instructions?")
                   )

          assert {:ok, question} = Context.put_trace(question, trace)
          reply = Chat.Plugin.ingest(state.agent, :questions, question) |> Runtime.reply()
          assert_receive {:grant_withdrawn, {:ok, %{active: false}}}

          assert {:ok, %{recall_count: 0, inputs: [], text: text}} = reply
          assert text == "No current evidence is available."
          assert_receive {Telegram, ^id, %{"text" => ^text}}, 1_000
        end)
      after
        :telemetry.detach(handler)
      end
    after
      Run.stop(run)
    end
  end

  def withdraw(
        _,
        _,
        %{trace_id: trace, action_name: "jido_memory_recall_granted"},
        {trace, run, owner}
      ) do
    result =
      SQLite.in_run(run, fn ->
        Ash.get!(Grant, "42") |> Ash.update(%{active: false})
      end)

    send(owner, {:grant_withdrawn, result})
  end

  def withdraw(_, _, _, _), do: :ok
end
