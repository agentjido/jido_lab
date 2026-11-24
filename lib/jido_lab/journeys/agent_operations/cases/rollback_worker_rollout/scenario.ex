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
      packages: ~w(jido ash_jido jido_praxis jido_realm jido_ui),
      fixture: "Local Realm definitions, SQLite job and approval state, and two Jido workers",
      fields: [],
      trace: true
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
      step(
        "Reject a stale expected definition",
        {"ops.rollout.stale-replacement", %{}},
        &stale/2
      ),
      step(
        "Roll back the canary",
        {"ops.rollout.replace", %{operation: "rollback"}},
        &restored/2
      ),
      step(
        "Reject the old activation's completion",
        {"ops.job.complete", &%{activation: &1.old_activation}},
        &late/2
      ),
      step(
        "Complete the job from the current activation",
        {"ops.job.complete", &%{activation: &1.current_activation}},
        &finished/2
      )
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

  defp advanced(state, %{activation: old, worker: id, release: 2}) do
    {:ok, Map.put(state, :old_activation, old),
     [{"Worker address", id}, {"Activation", old}, {"Canary version", 2}]}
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

  defp stale(state, %{release: 2, revision: revision}) do
    {:ok, state, [{"Canary version", 2}, {"Unchanged worker revision", revision}]}
  end

  defp restored(state, %{activation: current, worker: id, release: 1})
       when current != state.old_activation do
    with {:ok, %{phase: "restored", completed_by: nil}} <- record(state),
         {:ok, %{release: 1}} <- probe(state.services.canary, "queue") do
      {:ok, Map.put(state, :current_activation, current),
       [{"Worker address", id}, {"Activation", current}, {"Canary queue", "Passed"}]}
    else
      result -> {:error, {:rollback_did_not_restore_worker, result}}
    end
  end

  defp late(state, %{status: :stale}) do
    with {:ok, %{completed_by: nil}} <- record(state) do
      {:ok, state, [{"Job", "Pending"}, {"Discarded activation", state.old_activation}]}
    end
  end

  defp finished(state, %{status: :completed}) do
    with {:ok, %{completed_by: id}} when id == state.current_activation <- record(state) do
      {:ok, state, [{"Job", "Completed"}, {"Completion activation", id}]}
    else
      result -> {:error, {:wrong_worker_receipt, result}}
    end
  end

  defp probe(address, check) do
    signal = Signal.new!(@probe, %{check: check}, source: "/lab/agent-operations")
    Jido.call(Workers, address, signal) |> Runtime.reply()
  end

  defp record(state), do: SQLite.in_run(state.id, fn -> Ash.get(Record, state.id) end)
end
