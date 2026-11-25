defmodule Jido.Lab.Journeys.AgentOperations.Rollout do
  @moduledoc "Applies approved definition artifacts to a stable worker address."

  alias Jido.{AgentServer, Codec, Joi, Loom, Signal}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.HTN.Domain
  alias Jido.Lab.Journeys.AgentOperations.{Record, Worker, Workers}
  alias Jido.Lab.Runtime
  alias Jido.Lab.SQLite
  alias Jido.Lab.SQLite.Repo
  alias Jido.Realm.Host

  defmodule ApproveArtifact do
    use Jido.Action,
      name: "approve_worker_artifact",
      schema: Jido.Joi.object(%{approved?: Jido.Joi.boolean(), digest: Jido.Joi.string()})

    @impl true
    def run(%{approved?: true, digest: digest}, _context), do: {:ok, %{approved_digest: digest}}
    def run(_, _), do: {:error, :approval_required}
  end

  defmodule ProbeCanary do
    use Jido.Action,
      name: "probe_canary_identity",
      description: "Read the activation and version of the current canary worker.",
      schema: Joi.object(%{})

    @impl true
    def run(%{}, %{rollout_services: %{canary: address}}) do
      signal =
        Signal.new!("ops.worker.probe", %{check: "identity"}, source: "/lab/agent-operations")

      with {:ok, %{agent_activation_id: activation, turn_id: turn}} = outcome <-
             Jido.call(Workers, address, signal, timeout: 15_000, admission_timeout: 15_000),
           {:ok, %{release: release}} <- Runtime.reply(outcome) do
        {:ok, %{activation: activation, release: release, turn: turn}}
      end
    end
  end

  def inspect_canary(context) do
    params = %{
      input: "Read the canary worker identity.",
      tool_policy: %{requirement: :required},
      limits: %{model_calls: 2, tool_rounds: 1, tool_calls: 1, retries: 0}
    }

    with {:ok, %{response: %{status: :completed, request_id: request, tool_attempts: [attempt]}}} <-
           Jido.Exec.run(ReAct, params, context),
         %{status: :ok, tool_name: "probe_canary_identity", output: receipt} <- attempt do
      {:ok, %{request: request, tool_call: attempt.tool_call_id, receipt: receipt}}
    else
      {:error, _} = error -> error
      _ -> {:error, :canary_model_probe_failed}
    end
  end

  def stage(id, realm) do
    SQLite.in_run(id, fn ->
      with {:ok, bytes} <- Host.read(realm, "/worker-2.json"),
           {:ok, _definition} <- decode_release(bytes, 2),
           {:ok, rollback} <- Host.read(realm, "/worker-1.json"),
           {:ok, _definition} <- decode_release(rollback, 1) do
        Repo.transact(fn ->
          digest = digest(bytes)

          with {:ok, run} <- start_approval(digest),
               attrs = %{id: id, candidate: digest, rollback: digest(rollback), run_id: run.id},
               {:ok, _} <- Ash.create(Record, attrs) do
            {:ok, %{digest: digest, run: run.id}}
          end
        end)
      end
    end)
  end

  def approve(id, digest) do
    SQLite.in_run(id, fn ->
      Repo.transact(fn ->
        with {:ok, %{candidate: ^digest, phase: "staged"} = record} <- Ash.get(Record, id),
             {:ok, %{wait_points: [%{id: wait}]} = run} <- Loom.Storage.get_run(record.run_id),
             {:ok, approved} <-
               Loom.signal(run, %{kind: :approval_granted, run_id: run.id, wait_point_id: wait}),
             {:ok, %{status: :succeeded} = completed} <- Loom.step(approved),
             %{approved_digest: ^digest} <- Loom.snapshot(completed).projected_state,
             {:ok, _} <- Ash.update(record, %{phase: "approved"}) do
          {:ok, %{digest: digest, run: run.id}}
        else
          {:error, _} = error -> error
          _ -> {:error, :stale_rollout_approval}
        end
      end)
    end)
  end

  def apply(id, "advance", services), do: replace(id, services, "approved", "canary", :advance)
  def apply(id, "rollback", services), do: replace(id, services, "canary", "restored", :rollback)

  defp replace(id, %{realm: realm, canary: address}, from, to, operation) do
    SQLite.in_run(id, fn ->
      with {:ok, %{phase: ^from} = record} <- Ash.get(Record, id),
           {:ok, rollback} <- approved_definition(realm, 1, record.rollback),
           {:ok, candidate} <- approved_definition(realm, 2, record.candidate),
           {old, new} =
             if(operation == :advance, do: {rollback, candidate}, else: {candidate, rollback}),
           {:ok, restored} <- replace_worker(address, old, new),
           {:ok, _record} <- Ash.update(record, %{phase: to}) do
        snapshot = AgentServer.snapshot(restored)

        {:ok,
         %{
           activation: snapshot.agent_activation_id,
           worker: address.id,
           release: snapshot.agent.vsn
         }}
      else
        {:error, _} = error -> error
        _ -> {:error, :rollout_preconditions_changed}
      end
    end)
  end

  def probe_stale_replacement(%{canary: address, realm: realm}) do
    with {:ok, previous} <- Jido.resolve_agent(Workers, address),
         %{agent_revision: revision} <- AgentServer.snapshot(previous),
         {:ok, v1} <- load(realm, 1),
         {:error, {:agent_definition_conflict, _}} <- replace_worker(address, v1, v1),
         {:ok, restarted} <- Jido.resolve_agent(Workers, address),
         %{agent_revision: ^revision, agent: %{vsn: 2}} <- AgentServer.snapshot(restarted) do
      {:ok, %{release: 2, revision: revision}}
    else
      other -> {:error, {:unexpected_stale_replace, other}}
    end
  end

  defp replace_worker(address, old, new) do
    with {:ok, pid} <- Jido.resolve_agent(Workers, address),
         :ok <- Jido.stop_agent(Workers, pid) do
      case Jido.replace_agent(Workers, address, new, expected: old) do
        {:ok, ^address} ->
          Jido.activate_agent(Workers, address)

        {:error, {:agent_definition_conflict, _}} = conflict ->
          case Jido.activate_agent(Workers, address) do
            {:ok, _pid} -> conflict
            {:error, reason} -> {:error, {:restore_after_conflict_failed, reason}}
          end

        {:error, _} = error ->
          error
      end
    end
  end

  def complete(id, activation, %{canary: address}) do
    with {:ok, pid} <- Jido.resolve_agent(Workers, address),
         %{agent_activation_id: current} <- AgentServer.snapshot(pid) do
      SQLite.in_run(id, fn ->
        with {:ok, %{phase: "restored"} = record} <- Ash.get(Record, id) do
          if current == activation do
            finish(record, current)
          else
            {:ok, %{status: :stale, worker: address.id}}
          end
        end
      end)
    end
  end

  defp finish(%{completed_by: recorded}, _activation) when is_binary(recorded),
    do: {:ok, %{status: :replayed, completed_by: recorded}}

  defp finish(%{completed_by: nil} = record, activation) do
    with {:ok, _record} <- Ash.update(record, %{completed_by: activation}) do
      {:ok, %{status: :completed}}
    end
  end

  defp start_approval(digest) do
    with {:ok, domain} <-
           "Worker rollout approval"
           |> Domain.new()
           |> Domain.compound("rollout", methods: [%{name: "approve", subtasks: ["confirm"]}])
           |> Domain.primitive("confirm", {ApproveArtifact, []})
           |> Domain.allow("ApproveArtifact", ApproveArtifact)
           |> Domain.root("rollout")
           |> Domain.build(),
         {:ok, definition} <- Loom.compile(domain),
         {:ok, run} <- Loom.start_run(definition, %{digest: digest}) do
      Loom.open_wait(run, %{kind: :approval, prompt: "Approve canary definition"})
    end
  end

  def load(realm, version) do
    with {:ok, bytes} <- Host.read(realm, "/worker-#{version}.json") do
      decode_release(bytes, version)
    end
  end

  defp approved_definition(realm, version, expected_digest) do
    with {:ok, bytes} <- Host.read(realm, "/worker-#{version}.json"),
         true <- digest(bytes) == expected_digest do
      decode_release(bytes, version)
    else
      false -> {:error, :rollout_preconditions_changed}
      {:error, _} = error -> error
    end
  end

  defp decode_release(bytes, version) do
    case Codec.decode_json(bytes, Worker.codec_options()) do
      {:ok, %{vsn: ^version} = definition} -> {:ok, definition}
      {:ok, %{vsn: other}} -> {:error, {:wrong_worker_release, version, other}}
      {:error, _} = error -> error
    end
  end

  def digest(bytes), do: :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower)
end
