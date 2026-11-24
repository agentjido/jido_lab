defmodule Jido.Lab.Journeys.IncidentResponse.TransferActiveIncident do
  alias Jido.{AgentServer, Loom, Signal}
  alias Jido.Lab.{ApprovalPanel, Runtime, SQLite}
  alias Jido.Lab.Journeys.IncidentResponse.{Agent, Incident, ProviderFixture, Record, Specialist}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Host

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../incident.ex",
      "../../specialist.ex",
      "../../record.ex",
      "../../provider_fixture.ex"
    ],
    definition: %{
      id: "transfer-active-incident",
      summary: "Transfer an incident during a parallel investigation and reject an old approval.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido ash_jido jido_praxis jido_connect jido_realm jido_chat jido_ui),
      fixture: "Two specialists, a local evidence Realm, SQLite, and Connect and Chat fixtures",
      fields: [],
      trace: true
    }

  @approval "incident.remediation.approve"
  @report "incident.specialist.report"

  @impl true
  def setup(_params) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-incident-" <> id)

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
    with {:ok, _repo} <- Record.start(state.id, Path.join(state.root, "incident.sqlite")),
         {:ok, journal} <- ProviderFixture.start(state.id),
         {:ok, agent} <- Runtime.start_agent(Agent, id: state.id, state: %{incident: state.id}),
         {:ok, database} <- start_specialist(state.id, "database"),
         {:ok, gateway} <- start_specialist(state.id, "gateway") do
      services = ProviderFixture.services(state.id, journal, state.realm)

      {:ok,
       Map.merge(state, %{
         agent: agent,
         database: database,
         gateway: gateway,
         journal: journal,
         services: services
       })}
    else
      {:error, _} = error ->
        close(state)
        error
    end
  end

  defp start_specialist(id, component) do
    Runtime.start_agent(Specialist, id: id <> "/" <> component, state: %{component: component})
  end

  @impl true
  def close(state) do
    for id <- [
          state.id,
          state.id <> "/database",
          state.id <> "/gateway",
          state.id <> "/gateway-next"
        ] do
      Runtime.stop_agent(id)
    end

    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    if journal = GenServer.whereis(ProviderFixture.name(state.id)), do: Elixir.Agent.stop(journal)
    Host.close(state.realm)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      step("Open the incident", {"incident.open", %{}}, &opened/2),
      {"Collect parallel specialist reports", &collect_initial/1},
      step(
        "Transfer to the night shift",
        {"incident.transfer", %{owner: "night-shift"}},
        &transferred/2
      ),
      step("Deliver the delayed report", {@report, & &1.delayed}, &obsolete/2),
      {"Collect reports for the current revision", &refresh/1},
      step("Stage the current evidence", {"incident.evidence.stage", %{}}, &staged/2),
      %Step{
        label: "Reject the former owner's approval",
        signal: {@approval, & &1.old_approval},
        call_options: &options/1,
        observe: fn _, _ -> {:error, :obsolete_owner_was_accepted} end,
        observe_error: &rejected/2
      },
      step(
        "Approve remediation as the new owner",
        {@approval, & &1.approval},
        &remediated(&1, &2, false)
      ),
      step(
        "Replay the approved remediation",
        {@approval, & &1.approval},
        &remediated(&1, &2, true)
      )
    ]
  end

  defp step(label, signal, observe),
    do: %Step{label: label, signal: signal, observe: observe, call_options: &options/1}

  defp options(state), do: [context: %{services: state.services}]

  defp opened(state, %{owner: "day-shift", revision: 1, run: run}) do
    with {:ok, %{status: :waiting}} <- snapshot(state, run) do
      {:ok, Map.put(state, :run, run),
       [{"Owner", "day-shift"}, {"Revision", 1}, {"Loom run", run}]}
    end
  end

  defp collect_initial(state) do
    with {:ok, [database, gateway]} <- parallel(state, state.gateway, 1),
         {:ok, %{status: :current, revision: 1}} <- deliver(state, database),
         {:ok, %{reports: %{"database" => ^database}}} <- record(state) do
      {:ok, Map.put(state, :delayed, gateway),
       [{"Reports collected", 2}, {"Reports delivered", 1}]}
    else
      result -> {:error, {:initial_reports_failed, result}}
    end
  end

  defp transferred(state, %{owner: "night-shift", revision: 2, receipt: receipt}) do
    with :ok <- Runtime.stop_agent(state.gateway),
         false <- Process.alive?(state.gateway),
         {:ok, %{owner: "night-shift", revision: 2, receipt: ^receipt, reports: reports}}
         when map_size(reports) == 0 <- record(state),
         %{handover: [text], writes: []} <- ProviderFixture.snapshot(state.journal),
         true <- String.contains?(text, "night-shift") do
      {:ok, state, [{"Owner", "night-shift"}, {"Revision", 2}, {"Handover message", receipt}]}
    else
      result -> {:error, {:unverified_handover, result}}
    end
  end

  defp obsolete(state, %{status: :obsolete, revision: 1}) do
    delayed = state.delayed

    with {:ok, %{obsolete: ^delayed, reports: reports, operation: nil}}
         when map_size(reports) == 0 <- record(state) do
      {:ok, state, [{"Archived revision", 1}, {"Current reports", 0}]}
    end
  end

  defp refresh(state) do
    with {:ok, next} <-
           Runtime.start_agent(Specialist,
             id: state.id <> "/gateway-next",
             state: %{component: "gateway"}
           ),
         {:ok, [database, gateway]} <- parallel(state, next, 2),
         {:ok, %{status: :current}} <- deliver(state, database),
         {:ok, %{status: :current}} <- deliver(state, gateway) do
      {:ok, state, [{"Current revision", 2}, {"Current reports", 2}]}
    end
  end

  defp parallel(state, gateway, revision) do
    tasks =
      Enum.map([state.database, gateway], fn agent ->
        Task.Supervisor.async_nolink(Jido.Lab.FixtureTasks, fn ->
          Runtime.call(
            agent,
            Signal.new!("incident.specialist.inspect", %{revision: revision},
              source: "/lab/incident"
            ),
            options(state)
          )
        end)
      end)

    case Task.await_many(tasks, 5_000) do
      [{:ok, database}, {:ok, gateway}] -> {:ok, [database, gateway]}
      results -> {:error, {:specialist_failed, results}}
    end
  end

  defp deliver(state, report),
    do:
      Runtime.call(state.agent, Signal.new!(@report, report, source: "/lab/incident/specialist"))

  defp staged(state, %{owner: "night-shift", revision: 2, digest: digest}) do
    with {:ok, bytes} <- Host.read(state.realm, "/evidence.json"),
         ^digest <- Incident.digest(bytes),
         %{"revision" => 2, "reports" => [%{"revision" => 2}, %{"revision" => 2}]} <-
           Jason.decode!(bytes),
         {:ok, approval} <- approval(state, "night-shift", digest),
         {:ok, old} <- approval(state, "day-shift", digest) do
      {:ok, Map.merge(state, %{approval: approval, old_approval: old, digest: digest}),
       [{"Evidence digest", digest}, {"Revision", 2}]}
    else
      result -> {:error, {:evidence_mismatch, result}}
    end
  end

  defp approval(state, owner, digest) do
    %{agent_address: address} = AgentServer.snapshot(state.agent)

    ApprovalPanel.signal(address, %{
      id: "incident-evidence",
      label: "Approve current evidence",
      event: @approval,
      revision: 2,
      input: %{"owner" => owner, "revision" => 2, "digest" => digest}
    })
  end

  defp rejected(state, %{details: %{reason: :stale_incident_approval}}) do
    with %{writes: []} <- ProviderFixture.snapshot(state.journal) do
      {:ok, state, [{"Remediation requests", 0}]}
    end
  end

  defp remediated(state, %{revision: 2, operation: operation, replay: replay}, replay) do
    digest = state.digest

    with {:ok, %{owner: "night-shift", operation: ^operation, approved: ^digest}} <- record(state),
         {:ok,
          %{
            status: :succeeded,
            projected_state: %{approved_evidence: %{digest: ^digest, revision: 2}}
          }} <-
           snapshot(state, state.run),
         %{
           handover: [_],
           writes: [%{"revision" => 2, "owner" => "night-shift", "digest" => ^digest}]
         } <-
           ProviderFixture.snapshot(state.journal) do
      {:ok, state,
       [
         {"Remediation requests", 1},
         {"Handover receipts", 1},
         {"Approved revision", 2},
         {"Evidence digest", digest}
       ]}
    else
      result -> {:error, {:unexpected_remediation, result}}
    end
  end

  defp record(state), do: SQLite.in_run(state.id, fn -> Ash.get(Record, state.id) end)

  defp snapshot(state, run),
    do: SQLite.in_run(state.id, fn -> Loom.Storage.get_snapshot(:run, run) end)
end
