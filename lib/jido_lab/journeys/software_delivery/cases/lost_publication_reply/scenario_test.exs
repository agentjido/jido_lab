defmodule Jido.Lab.Journeys.SoftwareDelivery.LostPublicationReplyTest do
  use ExUnit.Case, async: true

  alias Jido.Signal
  alias Jido.Lab.{GitFixture, Run, Runtime}
  alias Jido.Lab.Journeys.SoftwareDelivery.{Job, Storage}
  alias Jido.Lab.Journeys.SoftwareDelivery.LostPublicationReply, as: Scenario

  @tag :lab_verification
  test "recovers the existing draft after a lost reply" do
    evidence = verify("after-create")
    assert evidence["Draft disposition"] == "reconciled"
    assert evidence["Create requests"] == 1
  end

  @tag :lab_verification
  test "creates the draft after the first request failed before the effect" do
    evidence = verify("before-create")
    assert evidence["Draft disposition"] == "created"
    assert evidence["Create requests"] == 2
  end

  @tag :lab_verification
  test "an out-of-scope Harness edit cannot move the candidate branch" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"failure" => "after-create"})

    try do
      assert %Run{status: :running, next: 1, state: state} = Run.step(run)

      signal =
        Signal.new!(
          "factory.candidate.prepare",
          %{instruction: "Change README.md and an extra file"},
          source: "/lab/software-factory"
        )

      assert {:error, %{details: %{reason: :checkout_has_local_changes}}} =
               Runtime.call(state.agent, signal,
                 context: %{factory_services: state.services},
                 timeout: 25_000
               )

      assert File.read!(Path.join(state.checkout, "extra.txt")) == "Out of scope\n"
      assert GitFixture.resolve(state.checkout, "candidate") == {:ok, state.services.base}
      assert {:ok, original} = GitFixture.read(state.checkout, state.services.base, "README.md")
      assert File.read!(Path.join(state.checkout, "README.md")) == original

      assert {:ok, %{candidate: nil}} =
               Storage.in_run(state.id, fn -> Ash.get(Job, state.id) end)
    after
      Run.stop(run)
    end
  end

  defp verify(failure) do
    assert {:ok, run} =
             Run.start(Map.put(Scenario.definition(), :module, Scenario), %{"failure" => failure})

    completed = Run.complete(run)
    assert completed.status == :passed, inspect(completed.history, limit: :infinity)
    assert completed.state == nil

    actions = Enum.map(completed.traces[1].actions, & &1.name)

    assert ["load_pending_job", "run_worker_and_commit", first, second | draft_actions] = actions
    assert Enum.sort([first, second]) == ~w(check_committed_bytes review_committed_paths)
    assert Enum.count(draft_actions, &(&1 == "jido_ai_call_model")) == 1
    assert List.last(draft_actions) == "record_candidate_and_wait"

    refute Enum.any?(completed.traces, fn {step, trace} ->
             step > 1 and Enum.any?(trace.actions, &(&1.name == "jido_ai_call_model"))
           end)

    steps = Map.new(completed.history, fn {label, evidence} -> {label, Map.new(evidence)} end)

    intake = steps["Admit the issue from Telegram"]
    prepared = steps["Prepare and check the candidate"]
    recovery = steps["Recover and publish the checked draft"]
    replay = steps["Replay publication"]

    assert intake["Job ID"] == recovery["Job ID"]
    assert intake["Loom run"] == recovery["Loom run"]
    assert prepared["Candidate commit"] == recovery["Draft head commit"]
    assert recovery["Draft title"] == "Document project setup"
    assert prepared["Draft title"] == recovery["Draft title"]
    assert is_binary(prepared["Draft model request"])
    assert prepared["Draft model request"] == recovery["Draft model request"]

    assert prepared["Harness completion cursor"] > 1
    assert {:error, :not_found} = Jido.Harness.Run.info(prepared["Harness run"])

    assert prepared["Harness run"] ==
             steps["Restart the runner and reopen SQLite"]["Restored Harness run"]

    assert recovery["Draft number"] == replay["Draft number"]
    assert replay["Draft count"] == 1
    assert replay["Chat replies"] == 1
    assert recovery["Telegram message ID"] == "900"
    assert replay["Telegram message ID"] == "900"

    recovery
  end
end
