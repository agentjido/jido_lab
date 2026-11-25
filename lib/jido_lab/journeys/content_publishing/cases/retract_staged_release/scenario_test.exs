defmodule Jido.Lab.Journeys.ContentPublishing.RetractStagedReleaseTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.{Run, Runtime, SQLite}
  alias Jido.Lab.Journeys.ContentPublishing.{ProviderFixture, Release}
  alias Jido.Lab.Journeys.ContentPublishing.RetractStagedRelease, as: Scenario
  alias Jido.{Loom, Signal}
  alias Jido.Lab.SQLite.Repo
  alias Jido.Realm.Host

  @tag :lab_verification
  test "a lost deletion reply recovers one deletion and prevents the second announcement" do
    assert verify("revoke") == {1, 0, 1}
  end

  @tag :lab_verification
  test "a valid source reaches both destinations once" do
    assert verify("retain") == {1, 1, 0}
  end

  @tag :lab_verification
  test "a changed draft or source cannot reuse the existing approval" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"source" => "retain"})

    try do
      assert %{status: :running, next: 1, state: state} = Run.step(run)
      opts = Enum.at(Scenario.steps(), 2).call_options.(state)
      assert {:ok, draft} = Host.read(state.realm, "/manifest.txt")
      assert :ok = Host.write(state.realm, "/manifest.txt", "Changed model draft")

      assert {:error, %{details: %{reason: :manifest_changed}}} =
               Runtime.call(state.agent, state.approval, opts)

      assert :ok = Host.write(state.realm, "/manifest.txt", draft)
      assert :ok = ProviderFixture.revise(state.journal, "Updated export notes.")

      assert {:error, %{details: %{reason: :release_source_changed}}} =
               Runtime.call(state.agent, state.approval, opts)

      assert %{sends: [], deletes: []} = ProviderFixture.snapshot(state.journal)

      assert {:ok, %{approved_digest: nil, first_message: nil}} =
               SQLite.in_run(state.id, fn -> Ash.get(Release, state.id) end)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "an unknown first announcement stays pending across approval retry" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"source" => "retain"})

    try do
      assert %{status: :running, next: 2, state: state} = run |> Run.step() |> Run.step()
      assert :ok = ProviderFixture.lose_send_reply(state.journal)
      approve = Enum.at(Scenario.steps(), 2)
      opts = approve.call_options.(state)

      assert {:error, _} = Runtime.call(state.agent, state.approval, opts)

      assert {:error, %{details: %{reason: :first_announcement_unconfirmed}}} =
               Runtime.call(state.agent, state.approval, opts)

      finalize = Signal.new!("content.release.finalize", %{}, source: "/lab/publishing")

      assert {:error, %{details: %{reason: :first_announcement_unconfirmed}}} =
               Runtime.call(state.agent, finalize, opts)

      assert %{sends: [%{room: "42"}], deletes: []} = ProviderFixture.snapshot(state.journal)

      digest = state.digest

      assert {:ok, %{approved_digest: ^digest, first_message: nil}} =
               SQLite.in_run(state.id, fn -> Ash.get(Release, state.id) end)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "a failed receipt write keeps the Loom retraction waiting" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"source" => "revoke"})

    try do
      assert %{status: :running, next: 5, state: state} =
               Enum.reduce(1..5, run, fn _, r -> Run.step(r) end)

      finalize = Signal.new!("content.release.finalize", %{}, source: "/lab/publishing")
      opts = [context: %{release_services: state.services}]

      assert {:error, %{details: %{reason: :deletion_unconfirmed}}} =
               Runtime.call(state.agent, finalize, opts)

      SQLite.in_run(state.id, fn ->
        Repo.query!("""
        CREATE TRIGGER fail_retraction BEFORE UPDATE OF deleted ON content_releases
        WHEN NEW.deleted = 1 BEGIN SELECT RAISE(ABORT, 'fixture receipt write failed'); END
        """)
      end)

      assert {:error, _} = Runtime.call(state.agent, finalize, opts)

      SQLite.in_run(state.id, fn ->
        assert {:ok, %{status: :waiting}} = Loom.Storage.get_run(state.run_id)
        assert {:ok, %{deleted: false}} = Ash.get(Release, state.id)
        Repo.query!("DROP TRIGGER fail_retraction")
      end)

      assert {:ok, %{deleted: true}} = Runtime.call(state.agent, finalize, opts)
      assert %{removed: [_], sends: [%{room: "42"}]} = ProviderFixture.snapshot(state.journal)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "an unknown second announcement leaves the playbook pending" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"source" => "retain"})

    try do
      assert %{status: :running, next: 3, state: state} =
               run |> Run.step() |> Run.step() |> Run.step()

      finalize = Signal.new!("content.release.finalize", %{}, source: "/lab/publishing")
      opts = [context: %{release_services: state.services}]
      assert :ok = ProviderFixture.lose_send_reply(state.journal)
      assert {:error, _} = Runtime.call(state.agent, finalize, opts)

      SQLite.in_run(state.id, fn ->
        assert {:ok, %{status: :waiting}} = Loom.Storage.get_run(state.run_id)
        assert {:ok, %{second_pending: true, second_message: nil}} = Ash.get(Release, state.id)
      end)

      assert {:error, %{details: %{reason: :second_announcement_unconfirmed}}} =
               Runtime.call(state.agent, finalize, opts)

      assert %{sends: [%{room: "42"}, %{room: "84"}], deletes: []} =
               ProviderFixture.snapshot(state.journal)
    after
      Run.stop(run)
    end
  end

  defp verify(mode) do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"source" => mode})
    completed = Run.complete(run)
    assert completed.status == :passed, inspect(completed.history, limit: :infinity)
    assert completed.state == nil
    steps = Map.new(completed.history, fn {label, evidence} -> {label, Map.new(evidence)} end)

    for index <- [6, 8, 9] do
      assert Enum.map(completed.traces[index].actions, & &1.name) ==
               ~w(check_approved_source finalize_release)
    end

    staged = steps["Stage the release manifest"]
    final = steps["Recover and verify the publication"]
    assert staged["Loom run"] == steps["Replay the stage signal"]["Original Loom run"]
    assert steps["Replay the stage signal"]["Source reads"] == 1
    assert steps["Reject a different release source"]["Changed source"] == "Rejected"
    assert steps["Reject changed destinations after approval"]["Provider sends"] == 1
    assert steps["Reject changed destinations after approval"]["Provider delete calls"] == 0
    assert staged["Manifest digest"] == final["Manifest digest"]
    assert staged["Manifest digest"] != staged["Source digest"]
    assert is_binary(staged["Model request"])
    assert staged["Loom run"] == final["Loom run"]

    {final["First announcements"], final["Second announcements"], final["Messages deleted"]}
  end
end
