defmodule Jido.Lab.Journeys.IncidentResponse.Incident do
  @moduledoc "Transfers incident ownership and fences approvals by evidence revision."

  alias Jido.{Chat, Connect, Loom}
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.HTN.{Domain, Playbook}
  alias Jido.Lab.Journeys.IncidentResponse.Record
  alias Jido.Lab.SQLite
  alias Jido.Realm.Host

  defmodule ApproveEvidence do
    use Jido.Action,
      name: "approve_incident_evidence",
      schema: Jido.Joi.object(%{approved?: Jido.Joi.boolean(), evidence: Jido.Joi.map()})

    @impl true
    def run(%{approved?: true, evidence: evidence}, _), do: {:ok, %{approved_evidence: evidence}}
    def run(_, _), do: {:error, :incident_approval_required}
  end

  def start(id) do
    SQLite.in_run(id, fn ->
      with {:ok, definition} <- definition(),
           {:ok, run} <- Loom.start_run(definition, %{}),
           {:ok, _run} <-
             Loom.open_wait(run, %{kind: :external_signal, payload: %{state_key: :evidence}}),
           {:ok, record} <- Ash.create(Record, %{id: id, run: run.id}) do
        {:ok, %{owner: record.owner, revision: record.revision, run: record.run}}
      end
    end)
  end

  def transfer(id, "night-shift", services) do
    with_incident(id, fn
      %{owner: "night-shift", receipt: receipt} ->
        {:ok, %{receipt: receipt, duplicate: true}}

      %{owner: "day-shift"} = record ->
        with {:ok, %{data: %{"result" => %{"id" => receipt}}}} <-
               Chat.send_text(
                 services.chat,
                 services.room,
                 "Incident #{id} transferred to night-shift"
               ),
             {:ok, saved} <-
               Ash.update(record, %{
                 owner: "night-shift",
                 revision: 2,
                 receipt: receipt,
                 reports: %{}
               }) do
          {:ok,
           %{owner: saved.owner, revision: saved.revision, receipt: receipt, duplicate: false}}
        end
    end)
  end

  def report(id, %{"component" => component, "revision" => revision} = report) do
    with_incident(id, fn record ->
      if revision == record.revision do
        with {:ok, _} <-
               Ash.update(record, %{reports: Map.put(record.reports, component, report)}) do
          {:ok, %{status: :current, revision: revision}}
        end
      else
        with {:ok, _} <- Ash.update(record, %{obsolete: report}) do
          {:ok, %{status: :obsolete, revision: revision}}
        end
      end
    end)
  end

  def stage(id, services) do
    with_incident(id, fn record ->
      with ["database", "gateway"] <- Enum.sort(Map.keys(record.reports)),
           reports = Map.values(record.reports) |> Enum.sort_by(& &1["component"]),
           bytes = Jason.encode!(%{revision: record.revision, reports: reports}),
           digest = digest(bytes),
           :ok <- Host.write(services.realm, "/evidence.json", bytes),
           {:ok, run} <- Loom.Storage.get_run(record.run),
           {:ok, run} <-
             resolve(run, :external_signal, :external_signal, %{
               digest: digest,
               revision: record.revision
             }),
           {:ok, _} <- Loom.open_wait(run, %{kind: :approval}) do
        {:ok, %{owner: record.owner, revision: record.revision, digest: digest}}
      else
        {:error, _} = error -> error
        _ -> {:error, :incomplete_incident_evidence}
      end
    end)
  end

  def approve(id, %{"owner" => owner, "revision" => revision, "digest" => digest}, services) do
    with_incident(id, fn record ->
      with true <- owner == record.owner and revision == record.revision,
           {:ok, bytes} <- Host.read(services.realm, "/evidence.json"),
           ^digest <- digest(bytes),
           {:ok, run} <- Loom.Storage.get_run(record.run),
           {:ok, %{status: :succeeded} = done} <- approve_run(run),
           %{approved_evidence: %{digest: ^digest, revision: ^revision}} <-
             Loom.snapshot(done).projected_state,
           {:ok, saved} <- Ash.update(record, %{approved: digest}) do
        remediate(saved, services.github)
      else
        {:error, _} = error -> error
        _ -> {:error, :stale_incident_approval}
      end
    end)
  end

  defp approve_run(%{status: :succeeded} = run), do: {:ok, run}

  defp approve_run(run) do
    with {:ok, run} <- resolve(run, :approval, :approval_granted, %{}), do: Loom.step(run)
  end

  defp remediate(%{operation: number} = record, _github) when is_integer(number),
    do: {:ok, %{operation: number, revision: record.revision, replay: true}}

  defp remediate(record, github) do
    input = %{
      repo: github.queue,
      title: "Approved incident remediation",
      body:
        Jason.encode!(%{
          incident: record.id,
          revision: record.revision,
          digest: record.approved,
          owner: record.owner
        })
    }

    with {:ok, %{number: number}} <-
           Transport.with_request_options(github.transport, fn ->
             Connect.invoke(Connect.GitHub, "github.issue.create", input, github.options)
           end),
         {:ok, _} <- Ash.update(record, %{operation: number}) do
      {:ok, %{operation: number, revision: record.revision, replay: false}}
    end
  end

  defp with_incident(id, fun) do
    SQLite.in_run(id, fn ->
      with {:ok, record} <- Ash.get(Record, id), do: fun.(record)
    end)
  end

  defp resolve(run, wait_kind, signal_kind, payload) do
    case Enum.find(run.wait_points, &(&1.kind == wait_kind and &1.status == :open)) do
      %{id: wait} ->
        Loom.signal(run, %{
          kind: signal_kind,
          run_id: run.id,
          wait_point_id: wait,
          payload: payload
        })

      nil ->
        {:error, :incident_wait_missing}
    end
  end

  defp definition do
    with {:ok, domain} <-
           "Incident response"
           |> Domain.new()
           |> Domain.compound("response",
             methods: [%{name: "approve_evidence", subtasks: ["confirm"]}]
           )
           |> Domain.primitive("confirm", {ApproveEvidence, []})
           |> Domain.allow("ApproveEvidence", ApproveEvidence)
           |> Domain.root("response")
           |> Domain.build(),
         {:ok, playbook} <-
           Playbook.new(%{
             schema_version: 1,
             id: "lab/incident-handover",
             name: "Incident handover",
             version: "v001",
             status: "active",
             default_entrypoint: "response",
             domain: domain,
             entrypoints: [
               %{
                 id: "response",
                 name: "Approve the current incident evidence",
                 summary: "Wait for the incident owner to approve the collected reports.",
                 root_tasks: ["response"]
               }
             ]
           }) do
      Loom.compile(playbook)
    end
  end

  def digest(bytes), do: :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower)
end
