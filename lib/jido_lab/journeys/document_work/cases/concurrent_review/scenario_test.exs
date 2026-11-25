defmodule Jido.Lab.Journeys.DocumentWork.ConcurrentReviewTest do
  use ExUnit.Case, async: true

  alias Jido.{Chat, Connect}
  alias Jido.Lab.{Run, Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.DocumentWork.ConcurrentReview, as: Scenario
  alias Jido.Lab.Journeys.DocumentWork.{DocsFixture, Record}
  alias Jido.Signal

  @tag :lab_verification
  test "the current provider and chat edits both reach one approved revision" do
    assert {:ok, run} =
             Run.start(Map.put(Scenario.definition(), :module, Scenario), %{
               "write_reply" => "normal"
             })

    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    replay = evidence["Replay the review comment and reject changed content"]
    assert replay["Identical replay accepted"]
    assert replay["Changed replay refused"]
    assert evidence["Submit approval for the old provider revision"]["Successful writes"] == 0

    assert evidence["Stage a draft against the first revision"]["Browser plan override"] ==
             "Rejected"

    original = evidence["Stage a draft against the first revision"]
    fresh = evidence["Deliver the change notice and rebuild the draft"]
    assert original["Prepared action ID"] != fresh["Prepared action ID"]
    assert original["Model request"] != fresh["Model request"]

    assert evidence["Approve and write the reconciled draft"]["Published revision"] == "rev-3"
    assert evidence["Replay the provider change notice"]["Successful writes"] == 1
  end

  @tag :lab_verification
  test "a caption on an unsupported media group is not a document review" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"write_reply" => "normal"})

    try do
      state = run.state
      [%{client: client}] = Chat.Plugin.connections(state.agent)

      update =
        Telegram.update(43, 42, "Attachment caption")
        |> put_in(["message", "document"], %{
          "file_id" => "notes-1",
          "file_name" => "notes.txt",
          "mime_type" => "text/plain"
        })

      assert {:ok, %{signals: [%{data: %{"media" => [media]} = data, subject: subject}]}} =
               Chat.normalize(client, update)

      assert {:ok, signal} =
               Chat.Signal.Policy.new(
                 Chat.Signal.MessageReceived,
                 %{data | "media" => [media, media]},
                 source: client.source,
                 subject: subject
               )

      assert {:error, %{details: %{reason: :unsupported_document_media}}} =
               Chat.Plugin.ingest(state.agent, :documents, signal) |> Runtime.reply()

      assert {:ok, nil} =
               SQLite.in_run(state.id, fn ->
                 Ash.get(Record, state.id, not_found_error?: false)
               end)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "a change notice reconciles an applied write after its reply is lost" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"write_reply" => "lost"})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Approve and write the reconciled draft"]["Published receipt"] == "Pending"
    assert evidence["Replay the provider change notice"]["Published revision"] == "rev-3"
    assert evidence["Replay the provider change notice"]["Successful writes"] == 1
  end

  @tag :lab_verification
  test "approval for a different prepared action leaves the reviewed document unchanged" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"write_reply" => "normal"})

    try do
      assert %{status: :running, next: 3, state: state} =
               run |> Run.step() |> Run.step() |> Run.step()

      data = state.approval.data
      signal = put_in(data["input"]["plan_id"], "other-plan")

      assert {:error, %{details: %{reason: :document_approval_changed}}} =
               Runtime.call(
                 state.agent,
                 Signal.new!("documents.review.approve", signal, source: "/lab/documents"),
                 context: %{docs: state.docs}
               )

      assert DocsFixture.snapshot(state.id).writes == []

      assert {:ok, %{approved_digest: nil}} =
               SQLite.in_run(state.id, fn -> Ash.get(Record, state.id) end)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "an expired Connect plan leaves no unresolved write intent" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"write_reply" => "normal"})

    try do
      assert %{status: :running, next: 3, state: state} =
               run |> Run.step() |> Run.step() |> Run.step()

      assert {:ok, %{prepared: prepared}} =
               SQLite.in_run(state.id, fn -> Ash.get(Record, state.id) end)

      assert {:ok, plan} = Connect.PreparedAction.load(prepared)
      docs = %{state.docs | options: Keyword.put(state.docs.options, :now, plan.expires_at)}

      assert {:error, %Connect.Error.AuthError{reason: :prepared_action_expired}} =
               Runtime.call(state.agent, state.approval, context: %{docs: docs})

      assert DocsFixture.snapshot(state.id).writes == []

      assert {:ok, %{approved_digest: nil}} =
               SQLite.in_run(state.id, fn -> Ash.get(Record, state.id) end)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "another document with the same revision and contents cannot use the saved review" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"write_reply" => "normal"})

    try do
      assert %{status: :running, next: 3, state: state} =
               run |> Run.step() |> Run.step() |> Run.step()

      opts = [context: %{docs: %{state.docs | id: "release-copy"}}]
      stage = Signal.new!("documents.review.stage", %{}, source: "/lab/documents")

      assert {:error, %{details: %{reason: :review_document_changed}}} =
               Runtime.call(state.agent, stage, opts)

      assert {:error, %{details: %{reason: :review_document_changed}}} =
               Runtime.call(state.agent, state.approval, opts)

      assert {:ok, %{document: "release", base: "rev-1", approved_digest: nil}} =
               SQLite.in_run(state.id, fn -> Ash.get(Record, state.id) end)

      assert DocsFixture.snapshot(state.id).writes == []
    after
      Run.stop(run)
    end
  end
end
