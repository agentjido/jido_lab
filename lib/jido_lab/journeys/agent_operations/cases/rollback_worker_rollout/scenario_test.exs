defmodule Jido.Lab.Journeys.AgentOperations.RollbackWorkerRolloutTest do
  use ExUnit.Case, async: true

  alias Jido.Signal
  alias Jido.Lab.{Run, Runtime, SQLite}
  alias Jido.Lab.Journeys.AgentOperations.{Record, Workers}
  alias Jido.Realm.Host
  alias Jido.Lab.Journeys.AgentOperations.RollbackWorkerRollout, as: Scenario

  @tag :lab_verification
  test "a valid rollback definition cannot be staged as the next release" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})

    try do
      state = run.state
      assert {:ok, rollback} = Host.read(state.realm, "/worker-1.json")
      assert :ok = Host.write(state.realm, "/worker-2.json", rollback)
      signal = Signal.new!("ops.rollout.stage", %{}, source: "/lab/agent-operations")

      assert {:error, %{details: %{reason: {:wrong_worker_release, 2, 1}}}} =
               Runtime.call(state.agent, signal, context: %{rollout_services: state.services})

      SQLite.in_run(state.id, fn ->
        assert {:ok, nil} = Ash.get(Record, state.id, not_found_error?: false)
        assert %{rows: [[0]]} = SQLite.Repo.query!("SELECT count(*) FROM loom_records")
      end)

      assert {:ok, canary} = Jido.resolve_agent(Workers, state.services.canary)
      assert %{agent: %{vsn: 1}} = Jido.AgentServer.snapshot(canary)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "rolls back the same canary address and rejects its old completion" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    steps = Map.new(result.history, fn {label, evidence} -> {label, Map.new(evidence)} end)
    advanced = steps["Replace the canary with version 2"]
    restored = steps["Roll back the canary"]
    assert advanced["Worker address"] == restored["Worker address"]
    assert advanced["Activation"] != restored["Activation"]
    assert steps["Keep each probe on its worker version"]["Canary queue"] == "Failed"
    assert steps["Keep each probe on its worker version"]["Control queue"] == "Passed"
    assert steps["Reject a stale expected definition"]["Canary version after conflict"] == 2
    assert steps["Reject a changed rollback artifact"]["Canary activation"] == "Unchanged"
    retired = steps["Hold the version 2 tool receipt"]
    current = steps["Read the restored worker's tool receipt"]
    assert retired["Activation"] != restored["Activation"]
    assert current["Activation"] == restored["Activation"]
    assert retired["Worker turn"] != current["Worker turn"]
    assert retired["Model request"] != current["Model request"]
    assert steps["Reject the old activation's completion"]["Job"] == "Pending"

    assert steps["Reject the old activation's completion"]["Discarded activation"] ==
             retired["Activation"]

    assert steps["Complete the job from the current activation"]["Job"] == "Completed"

    assert steps["Replay completion after a new worker activation"][
             "Original completion activation"
           ] ==
             steps["Complete the job from the current activation"]["Completion activation"]

    turn = steps["Submit a probe and release the caller handle"]["Submitted turn"]
    assert is_binary(turn)
    assert steps["Recover the probe result after passivation"]["Recovered turn"] == turn
    assert steps["Recover the probe result after passivation"]["Worker remains passivated"]

    assert steps["Acknowledge the exact result and accept a new probe"]["Acknowledged turn"] ==
             turn

    assert steps["Acknowledge the exact result and accept a new probe"]["Next probe passed"]

    quiesced = steps["Quiesce the canary and check admission"]
    resumed = steps["Resume the same canary and read its version"]
    assert quiesced["Canary admission"] == "Quiesced"
    assert quiesced["Control probe passed"]
    assert resumed["Canary activation"] == quiesced["Canary activation"]
    assert resumed["Canary probe passed"]

    cancelled = steps["Cancel the exact waiting probe"]
    assert cancelled["Input signal"] == "ops.worker.probe.wait"
    assert is_binary(cancelled["Cancelled turn"])
    assert cancelled["Wrong turn rejected"]
    assert cancelled["Wait removed"]
    assert cancelled["Next probe passed"]

    waiting = steps["Resume the original probe with a matching Signal"]
    assert waiting["Input signal"] == "ops.worker.ready"
    assert waiting["Resumed turn"] != cancelled["Cancelled turn"]
    assert waiting["Same wait after wrong request"]
    assert waiting["Exact replay returned saved result"]
    assert waiting["Changed replay rejected"]

    deadline = steps["Let a probe reach its stored Flow deadline"]
    assert is_integer(deadline["Stored deadline"])
    assert deadline["Flow deadline selected"]
    assert deadline["Next probe passed"]
  end
end
