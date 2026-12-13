defmodule Jido.Lab.Journeys.AgentOperations.RollbackWorkerRollout do
  alias Jido.{AgentServer, Codec, Loom, Signal}
  alias Jido.Lab.{ApprovalPanel, Runtime, SQLite}
  alias Jido.Lab.Journeys.AgentOperations.{Agent, Record, Rollout, Worker, Workers}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Host

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../rollout.ex", "../../worker.ex", "../../record.ex"],
    definition: %{
      id: "rollback-worker-rollout",
      primary_agent: %{module: Agent, file: "agent.ex"},
      summary: "Replace one worker at a stable address, catch a regression, and roll back.",
      packages: ~w(jido ash_jido jido_praxis jido_realm jidoka_ui),
      fixture: "Local Realm definitions, SQLite job and approval state, and two Jido workers",
      fields: [],
      trace: true,
      inference: :fixture
    }

  @approve "ops.rollout.approve"
  @probe "ops.worker.probe"

  @impl true
  def setup(_inputs) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-rollout-" <> id)

    with :ok <- File.mkdir(root),
         {:ok, realm} <- Host.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: root]) do
      start(%{id: id, root: root, realm: realm})
    else
      {:error, _} = error ->
        File.rm_rf(root)
        error
    end
  end

  defp start(state) do
    with {:ok, canary} <- Jido.agent_address(Workers, state.id <> "-canary"),
         {:ok, control} <- Jido.agent_address(Workers, state.id <> "-control") do
      start_workers(state, %{canary: canary, control: control, realm: state.realm})
    else
      {:error, _} = error ->
        close(state)
        error
    end
  end

  defp start_workers(state, services) do
    state = Map.put(state, :services, services)

    with :ok <- write_definition(state.realm, 1),
         :ok <- write_definition(state.realm, 2),
         {:ok, original} <- Rollout.load(state.realm, 1),
         {:ok, _repo} <- Record.start(state.id, Path.join(state.root, "rollout.sqlite")),
         :ok <- create_worker(services.canary, original),
         :ok <- create_worker(services.control, original),
         {:ok, agent} <- Runtime.start_agent(Agent, id: state.id, state: %{rollout_id: state.id}) do
      {:ok, Map.put(state, :agent, agent)}
    else
      {:error, _} = error ->
        close(state)
        error
    end
  end

  defp write_definition(realm, version) do
    with {:ok, bytes} <- Codec.encode_json(Worker.release(version), Worker.codec_options()) do
      Host.write(realm, "/worker-#{version}.json", bytes)
    end
  end

  defp create_worker(address, definition) do
    with {:ok, ^address} <- Jido.create_agent(Workers, address, definition),
         {:ok, worker} <- Jido.activate_agent(Workers, address) do
      AgentServer.await_ready(worker)
    end
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)

    if services = state[:services] do
      Enum.each([services.canary, services.control], fn address ->
        Jido.stop_agent(Workers, address.id)
        Jido.delete_agent(Workers, address)
      end)
    end

    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    Host.close(state.realm)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      step("Stage the proposed definition", {"ops.rollout.stage", %{}}, &staged/2),
      step("Approve the definition digest", {@approve, & &1.approval}, &approved/2),
      step(
        "Replace the canary with version 2",
        {"ops.rollout.replace", %{operation: "advance"}},
        &advanced/2
      ),
      {"Probe the canary and control workers", &probes/1},
      {"Keep each probe on its worker version", &reject_version_override/1},
      step(
        "Reject a stale expected definition",
        {"ops.rollout.stale-replacement", %{}},
        &stale/2
      ),
      inspect_step("Hold the version 2 tool receipt", :retired_receipt, 2),
      {"Change the rollback artifact on disk", &change_rollback/1},
      %Step{
        step(
          "Reject a changed rollback artifact",
          {"ops.rollout.replace", %{operation: "rollback"}},
          fn _, _ -> {:error, :changed_rollback_accepted} end
        )
        | observe_error: &rejected_rollback/2
      },
      step(
        "Roll back the canary",
        {"ops.rollout.replace", %{operation: "rollback"}},
        &restored/2
      ),
      step(
        "Reject the old activation's completion",
        {"ops.job.complete", &%{activation: &1.retired_receipt["activation"]}},
        &late/2
      ),
      inspect_step("Read the restored worker's tool receipt", :current_receipt, 1),
      step(
        "Complete the job from the current activation",
        {"ops.job.complete", &%{activation: &1.current_receipt["activation"]}},
        &finished/2
      ),
      {"Restart the worker after the job is complete", &restart_completed_worker/1},
      step(
        "Replay completion after a new worker activation",
        {"ops.job.complete", &%{activation: &1.next_activation}},
        &completion_replayed/2
      ),
      {"Submit a probe and release the caller handle", &submit_probe/1},
      {"Recover the probe result after passivation", &recover_probe/1},
      {"Acknowledge the exact result and accept a new probe", &acknowledge_probe/1},
      {"Quiesce the canary and check admission", &quiesce_canary/1},
      {"Resume the same canary and read its version", &resume_canary/1},
      {"Cancel the exact waiting probe", &cancel_waiting_probe/1},
      {"Resume the original probe with a matching Signal", &resume_waiting_probe/1},
      {"Let a probe reach its stored Flow deadline", &probe_deadline/1}
    ]
  end

  defp step(label, signal, observe) do
    %Step{
      label: label,
      signal: signal,
      observe: observe,
      call_options: fn state -> [context: %{rollout_services: state.services}] end
    }
  end

  defp inspect_step(label, receipt_key, release) do
    %Step{
      label: label,
      signal: {"ops.job.inspect", %{}},
      call_options: fn state ->
        [
          timeout: 30_000,
          admission_timeout: 30_000,
          context: %{
            rollout_services: state.services,
            jido_ai_inference_client: __MODULE__.ProbeFixture
          }
        ]
      end,
      observe: &inspected(&1, &2, receipt_key, release)
    }
  end

  defp inspected(state, %{request: request, tool_call: call, receipt: receipt}, key, release) do
    with %{"release" => ^release, "activation" => activation, "turn" => turn} <- receipt,
         {:ok, worker} <- Jido.resolve_agent(Workers, state.services.canary),
         %{agent_activation_id: ^activation} <- AgentServer.snapshot(worker),
         {:ok, %{completed_by: nil}} <- record(state) do
      {:ok, Map.put(state, key, receipt),
       [
         {"Activation", activation},
         {"Worker turn", turn},
         {"Model request", request},
         {"Tool call", call}
       ]}
    end
  end

  defmodule ProbeFixture do
    use Jido.Lab.Inference.Fixture

    def reply(%{role: :user}), do: {:tool, "canary-inspection", "probe_canary_identity", %{}}

    def reply(%{role: :tool, tool_call_id: "canary-inspection"}),
      do: {:text, "Worker identity read."}
  end

  defp staged(state, %{digest: digest, run: run}) do
    with {:ok, bytes} <- Host.read(state.realm, "/worker-2.json"),
         ^digest <- Rollout.digest(bytes),
         {:ok, %{candidate: ^digest, run_id: ^run, phase: "staged"}} <- record(state),
         %{agent_address: owner} <- AgentServer.snapshot(state.agent),
         {:ok, signal} <-
           ApprovalPanel.signal(owner, %{
             id: "rollout-artifact",
             label: "Approve version 2",
             event: @approve,
             revision: 1,
             input: %{"digest" => digest}
           }),
         {:ok, %{release: 1}} <- probe(state.services.canary, "queue") do
      {:ok, Map.merge(state, %{digest: digest, approval: signal, run: run}),
       [{"Artifact digest", digest}, {"Loom run", run}, {"Canary version", 1}]}
    else
      result -> {:error, {:rollout_not_staged, result}}
    end
  end

  defp approved(state, %{digest: digest, run: run}) do
    with {:ok, %{candidate: ^digest, run_id: ^run, phase: "approved"}} <- record(state),
         {:ok, %{status: :succeeded, projected_state: %{approved_digest: ^digest}}} <-
           SQLite.in_run(state.id, fn -> Loom.Storage.get_snapshot(:run, run) end) do
      {:ok, state, [{"Approved digest", digest}, {"Loom run", run}]}
    else
      result -> {:error, {:approval_missing, result}}
    end
  end

  defp advanced(state, %{activation: activation, worker: id, release: 2}) do
    {:ok, state, [{"Worker address", id}, {"Activation", activation}, {"Canary version", 2}]}
  end

  defp probes(state) do
    with {:ok, %{release: 2}} <- probe(state.services.canary, "identity"),
         {:error, %{details: %{reason: :queue_probe_failed}}} <-
           probe(state.services.canary, "queue"),
         {:ok, %{release: 1}} <- probe(state.services.control, "queue") do
      {:ok, state,
       [{"Input signal", @probe}, {"Canary queue", "Failed"}, {"Control queue", "Passed"}]}
    else
      result -> {:error, {:unexpected_worker_probes, result}}
    end
  end

  defp reject_version_override(state) do
    with {:error, %{details: %{reason: :queue_probe_failed}}} <-
           probe(state.services.canary, "queue", %{release: 1}),
         {:ok, %{release: 1}} <- probe(state.services.control, "queue", %{release: 2}) do
      {:ok, state, [{"Canary queue", "Failed"}, {"Control queue", "Passed"}]}
    else
      result -> {:error, {:probe_used_requested_version, result}}
    end
  end

  defp stale(state, %{release: 2, revision: revision}) do
    with {:ok, %{phase: "canary"}} <- record(state),
         {:ok, %{release: 2}} <- probe(state.services.canary, "identity") do
      {:ok, state,
       [{"Canary version after conflict", 2}, {"Unchanged worker revision", revision}]}
    end
  end

  defp change_rollback(state) do
    with {:ok, original} <- Host.read(state.realm, "/worker-1.json"),
         {:ok, candidate} <- Host.read(state.realm, "/worker-2.json"),
         {:ok, pid} <- Jido.resolve_agent(Workers, state.services.canary),
         :ok <- Host.write(state.realm, "/worker-1.json", candidate) do
      {:ok, Map.merge(state, %{rollback_bytes: original, canary: pid}),
       [{"Rollback artifact", "Changed"}]}
    end
  end

  defp rejected_rollback(state, %{details: %{reason: :rollout_preconditions_changed}}) do
    with {:ok, pid} when pid == state.canary <- Jido.resolve_agent(Workers, state.services.canary),
         {:ok, %{phase: "canary"}} <- record(state),
         :ok <- Host.write(state.realm, "/worker-1.json", state.rollback_bytes) do
      {:ok, state, [{"Changed artifact", "Rejected"}, {"Canary activation", "Unchanged"}]}
    end
  end

  defp rejected_rollback(_state, error), do: {:error, error}

  defp restored(state, %{activation: current, worker: id, release: 1}) do
    with true <- current != state.retired_receipt["activation"],
         {:ok, %{phase: "restored", completed_by: nil}} <- record(state),
         {:ok, %{release: 1}} <- probe(state.services.canary, "queue") do
      {:ok, Map.put(state, :current_activation, current),
       [{"Worker address", id}, {"Activation", current}, {"Canary queue", "Passed"}]}
    else
      result -> {:error, {:rollback_did_not_restore_worker, result}}
    end
  end

  defp late(state, %{status: :stale}) do
    with {:ok, %{completed_by: nil}} <- record(state) do
      {:ok, state,
       [{"Job", "Pending"}, {"Discarded activation", state.retired_receipt["activation"]}]}
    end
  end

  defp finished(state, %{status: :completed}) do
    with {:ok, %{completed_by: id}} when id == state.current_activation <- record(state) do
      {:ok, state, [{"Job", "Completed"}, {"Completion activation", id}]}
    else
      result -> {:error, {:wrong_worker_receipt, result}}
    end
  end

  defp restart_completed_worker(state) do
    address = state.services.canary

    with {:ok, worker} <- Jido.resolve_agent(Workers, address),
         :ok <- Jido.stop_agent(Workers, worker),
         {:ok, next} <- Jido.activate_agent(Workers, address),
         :ok <- AgentServer.await_ready(next),
         %{agent_activation_id: activation} when activation != state.current_activation <-
           AgentServer.snapshot(next) do
      {:ok, Map.put(state, :next_activation, activation), [{"New activation", activation}]}
    else
      result -> {:error, {:completed_worker_restart_failed, result}}
    end
  end

  defp completion_replayed(state, %{status: :replayed, completed_by: activation})
       when activation == state.current_activation do
    with {:ok, %{completed_by: ^activation}} <- record(state) do
      {:ok, state, [{"Original completion activation", activation}]}
    end
  end

  defp submit_probe(state) do
    turn = Jido.Id.uuid7()
    address = state.services.canary
    signal = Signal.new!(@probe, %{check: "queue"}, source: "/lab/agent-operations")

    with %AgentServer.Pending{turn_id: ^turn} = pending <-
           Jido.submit(Workers, address, signal, turn_id: turn, result_handoff: true),
         :ok <- AgentServer.abandon(pending),
         {:ok, %{status: :committed, durability: :durable, turn_id: ^turn} = result} <-
           await_turn(address, turn, 100),
         {:ok, %{check: "queue", release: 1}} <- Runtime.reply({:ok, result}) do
      {:ok, Map.put(state, :probe_result, result),
       [{"Input signal", @probe}, {"Submitted turn", turn}, {"Caller handle released", true}]}
    else
      result -> {:error, {:probe_handoff_failed, result}}
    end
  end

  defp await_turn(_address, _turn, 0), do: {:error, :probe_result_missing}

  defp await_turn(address, turn, attempts) do
    case Jido.turn_result(Workers, address, turn) do
      {:error, :not_found} ->
        Process.sleep(10)
        await_turn(address, turn, attempts - 1)

      result ->
        result
    end
  end

  defp recover_probe(state) do
    address = state.services.canary
    saved = state.probe_result

    with {:ok, worker} <- Jido.resolve_agent(Workers, address),
         :ok <- Jido.stop_agent(Workers, worker),
         false <- Process.alive?(worker),
         {:ok, ^saved} <- Jido.turn_result(Workers, address, saved.turn_id),
         {:error, :not_found} <- Jido.resolve_agent(Workers, address) do
      {:ok, state, [{"Recovered turn", saved.turn_id}, {"Worker remains passivated", true}]}
    else
      result -> {:error, {:probe_recovery_failed, result}}
    end
  end

  defp acknowledge_probe(state) do
    address = state.services.canary
    turn = state.probe_result.turn_id

    with {:error, :turn_result_mismatch} <-
           Jido.acknowledge_turn_result(Workers, address, Jido.Id.uuid7()),
         {:ok, _} <- Jido.turn_result(Workers, address, turn),
         :ok <- Jido.acknowledge_turn_result(Workers, address, turn),
         {:error, :not_found} <- Jido.turn_result(Workers, address, turn),
         {:ok, %{check: "identity", release: 1}} <- probe(address, "identity") do
      {:ok, state, [{"Acknowledged turn", turn}, {"Next probe passed", true}]}
    else
      result -> {:error, {:probe_acknowledgement_failed, result}}
    end
  end

  defp quiesce_canary(state) do
    %{canary: canary, control: control} = state.services
    signal = Signal.new!(@probe, %{check: "queue"}, source: "/lab/agent-operations")

    with {:ok, worker} <- Jido.resolve_agent(Workers, canary),
         {:ok,
          %{
            admission: :quiesced,
            queue_depth: 0,
            agent_activation_id: activation,
            agent_revision: revision
          }} <- AgentServer.quiesce(worker),
         {:error, :quiesced} <- Runtime.call(worker, signal),
         %{admission: :quiesced, agent_revision: ^revision} <- AgentServer.status(worker),
         {:ok, %{release: 1}} <- probe(control, "queue") do
      {:ok, Map.merge(state, %{quiesced_worker: worker, quiesced_activation: activation}),
       [
         {"Canary admission", "Quiesced"},
         {"Canary activation", activation},
         {"Control probe passed", true}
       ]}
    else
      result -> {:error, {:canary_did_not_quiesce, result}}
    end
  end

  defp resume_canary(state) do
    worker = state.quiesced_worker
    activation = state.quiesced_activation

    with {:ok, %{admission: :open, agent_activation_id: ^activation}} <-
           AgentServer.resume(worker),
         {:ok, ^worker} <- Jido.resolve_agent(Workers, state.services.canary),
         {:ok, %{release: 1}} <- probe(state.services.canary, "queue") do
      {:ok, state, [{"Canary activation", activation}, {"Canary probe passed", true}]}
    else
      result -> {:error, {:canary_did_not_resume, result}}
    end
  end

  defp cancel_waiting_probe(state) do
    address = state.services.canary
    request = Jido.Id.uuid7()

    signal =
      Signal.new!("ops.worker.probe.wait", %{request: request}, source: "/lab/agent-operations")

    pending = Jido.submit(Workers, address, signal, result_handoff: true)

    with {:ok, %{status: :waiting, turn_id: turn, waits: [_wait]}} <- AgentServer.await(pending),
         {:error, :stale_turn} <- Jido.cancel_turn(Workers, address, Jido.Id.uuid7()),
         %{active_turn_id: ^turn, work_state: :waiting} <- Jido.status(Workers, address),
         :ok <- Jido.cancel_turn(Workers, address, turn),
         {:ok, %{status: :cancelled, turn_id: ^turn, error: :cancelled, reply: nil}} <-
           Jido.turn_result(Workers, address, turn),
         :ok <- Jido.acknowledge_turn_result(Workers, address, turn),
         %{work_state: :idle, waits: []} <- Jido.status(Workers, address),
         {:ok, %{release: 1}} <- probe(address, "identity") do
      {:ok, state,
       [
         {"Input signal", signal.type},
         {"Cancelled turn", turn},
         {"Wrong turn rejected", true},
         {"Wait removed", true},
         {"Next probe passed", true}
       ]}
    else
      reply -> {:error, {:waiting_probe_cancel_failed, reply}}
    end
  end

  defp resume_waiting_probe(state) do
    address = state.services.canary
    request = Jido.Id.uuid7()

    input =
      Signal.new!("ops.worker.probe.wait", %{request: request}, source: "/lab/agent-operations")

    ready = Signal.new!("ops.worker.ready", %{request: request}, source: "/lab/agent-operations")
    different = put_in(ready.data.request, Jido.Id.uuid7())

    with {:ok, %{status: :waiting, turn_id: turn, waits: [wait]}} <-
           Jido.call(Workers, address, input),
         {:error, :wait_not_matched} <- Jido.call(Workers, address, different),
         %{active_turn_id: ^turn, work_state: :waiting, waits: [^wait]} <-
           Jido.status(Workers, address),
         {:ok, %{status: :committed, turn_id: ^turn} = committed} <-
           Jido.call(Workers, address, ready),
         {:ok, %{request: ^request}} <- Runtime.reply({:ok, committed}),
         {:ok, ^committed} <- Jido.call(Workers, address, ready),
         {:error, :conflicting_input_id} <- Jido.call(Workers, address, different) do
      {:ok, state,
       [
         {"Input signal", ready.type},
         {"Resumed turn", turn},
         {"Same wait after wrong request", true},
         {"Exact replay returned saved result", true},
         {"Changed replay rejected", true}
       ]}
    else
      result -> {:error, {:waiting_probe_resume_failed, result}}
    end
  end

  defp probe(address, check, extra \\ %{}) do
    signal = Signal.new!(@probe, Map.put(extra, :check, check), source: "/lab/agent-operations")
    Jido.call(Workers, address, signal) |> Runtime.reply()
  end

  defp probe_deadline(state) do
    address = state.services.canary
    input = Signal.new!("ops.worker.probe.deadline", %{}, source: "/lab/agent-operations")

    with {:ok, %{status: :waiting, turn_id: turn, waits: [%{options: [%{deadline: deadline}]}]}} <-
           Jido.call(Workers, address, input, result_handoff: true),
         {:ok, %{status: :committed, turn_id: ^turn} = result} <- await_turn(address, turn, 200),
         {:ok, %{status: :expired, fired_at: ^deadline}} <- Runtime.reply({:ok, result}),
         :ok <- Jido.acknowledge_turn_result(Workers, address, turn),
         {:ok, %{release: 1}} <- probe(address, "identity") do
      {:ok, state,
       [
         {"Input signal", input.type},
         {"Expired turn", turn},
         {"Stored deadline", deadline},
         {"Flow deadline selected", true},
         {"Next probe passed", true}
       ]}
    else
      result -> {:error, {:probe_deadline_failed, result}}
    end
  end

  defp record(state), do: SQLite.in_run(state.id, fn -> Ash.get(Record, state.id) end)
end
