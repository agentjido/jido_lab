defmodule Jido.Lab.Journeys.AgentOperations.Rollout do
  @moduledoc "Applies approved definition artifacts to a stable worker address."

  alias Jido.{AgentServer, Codec, Loom}
  alias Jido.HTN.Domain
  alias Jido.Lab.Journeys.AgentOperations.{Record, Worker, Workers}
  alias Jido.Lab.SQLite
  alias Jido.Realm.Host

  defmodule ApproveArtifact do
    use Jido.Action,
      name: "approve_worker_artifact",
      schema: Jido.Joi.object(%{approved?: Jido.Joi.boolean(), digest: Jido.Joi.string()})

    @impl true
    def run(%{approved?: true, digest: digest}, _context), do: {:ok, %{approved_digest: digest}}
    def run(_, _), do: {:error, :approval_required}
  end

  def stage(id, realm) do
    SQLite.in_run(id, fn ->
      with {:ok, bytes} <- Host.read(realm, "/worker-2.json"),
           {:ok, _definition} <- Codec.decode_json(bytes, Worker.codec_options()),
           digest = digest(bytes),
           {:ok, run} <- start_approval(digest),
           {:ok, _} <- Ash.create(Record, %{id: id, candidate: digest, run_id: run.id}) do
        {:ok, %{digest: digest, run: run.id}}
      end
    end)
  end

  def approve(id, digest) do
    SQLite.in_run(id, fn ->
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
  end

  def apply(id, "advance", services), do: replace(id, services, "approved", "canary", 1, 2)
  def apply(id, "rollback", services), do: replace(id, services, "canary", "restored", 2, 1)

  defp replace(id, %{realm: realm, canary: address}, from, to, expected, target) do
    SQLite.in_run(id, fn ->
      with {:ok, %{phase: ^from} = record} <- Ash.get(Record, id),
           {:ok, candidate} <- Host.read(realm, "/worker-2.json"),
           true <- digest(candidate) == record.candidate,
           {:ok, old} <- load(realm, expected),
           {:ok, new} <- load(realm, target),
           {:ok, pid} <- Jido.resolve_agent(Workers, address),
           :ok <- Jido.stop_agent(Workers, pid),
           {:ok, ^address} <- Jido.replace_agent(Workers, address, new, expected: old),
           {:ok, restored} <- Jido.activate_agent(Workers, address),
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
         :ok <- Jido.stop_agent(Workers, previous),
         {:ok, v1} <- load(realm, 1),
         {:error, {:agent_definition_conflict, _}} <-
           Jido.replace_agent(Workers, address, v1, expected: v1),
         {:ok, restarted} <- Jido.activate_agent(Workers, address),
         %{agent_revision: ^revision, agent: %{vsn: 2}} <- AgentServer.snapshot(restarted) do
      {:ok, %{release: 2, revision: revision}}
    else
      other -> {:error, {:unexpected_stale_replace, other}}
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

  defp finish(%{completed_by: revision}, revision), do: {:ok, %{status: :replayed}}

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
      Codec.decode_json(bytes, Worker.codec_options())
    end
  end

  def digest(bytes), do: :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower)
end
