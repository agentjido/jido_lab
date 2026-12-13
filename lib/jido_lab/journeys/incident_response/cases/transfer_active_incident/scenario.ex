defmodule Jido.Lab.Journeys.IncidentResponse.TransferActiveIncident do
  alias Jido.{AgentServer, Loom, Signal}
  alias Jido.Lab.{ApprovalPanel, Runtime, SQLite}
  alias Jido.Lab.Journeys.IncidentResponse.{Agent, Incident, ProviderFixture, Record, Specialist}
  alias __MODULE__.ModelFixture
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
      packages: ~w(jido ash_jido jido_praxis jido_connect jido_realm jido_chat jidoka_ui),
      fixture: "Two specialists, a local evidence Realm, SQLite, and Connect and Chat fixtures",
      fields: [],
      inference: :fixture,
      trace: true
    }

  @approval "incident.remediation.approve"
  @report "incident.specialist.report"
  @collect "incident.specialists.collect"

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
         {:ok, %{"database" => database, "gateway" => gateway}} <- specialists(state.id) do
      services =
        state.id
        |> ProviderFixture.services(journal, state.realm)
        |> Map.put(:inference_client, ModelFixture)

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

  defp specialists(id) do
    prefix = id <> "/"

    members =
      for {member_id, pid} <- Jido.list_agents(Runtime),
          String.starts_with?(member_id, prefix),
          %{agent: %{module: Specialist, state: %{component: component}}} <-
            [AgentServer.snapshot(pid)],
          into: %{},
          do: {component, pid}

    if map_size(members) == 2, do: {:ok, members}, else: {:error, :specialists_not_ready}
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    Runtime.stop_agent(state.id <> "/gateway-next")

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
      %Step{
        label: "Collect parallel specialist reports",
        signal: {@collect, %{revision: 1}},
        call_options: &specialist_options(&1, &1.gateway),
        observe: &collect_initial/2
      },
      step(
        "Transfer to the night shift",
        {"incident.transfer", %{owner: "night-shift"}},
        &transferred/2
      ),
      step("Deliver the delayed report", {@report, & &1.delayed}, &obsolete/2),
      {"Collect reports for the current revision", &refresh/1},
      step("Stage the current evidence", {"incident.evidence.stage", %{}}, &staged/2),
      step("Replay the evidence stage", {"incident.evidence.stage", %{}}, &replayed_stage/2),
      {"Reject a changed report for the same revision", &reject_changed_report/1},
      {"Reject a report for a future revision", &reject_future_report/1},
      %Step{
        label: "Reject the former owner's approval",
        signal: {@approval, & &1.old_approval},
        call_options: &options(&1, "day-shift"),
        observe: fn _, _ -> {:error, :obsolete_owner_was_accepted} end,
        observe_error: &rejected/2
      },
      %Step{
        label: "Reject the current approval from a different actor",
        signal: {@approval, & &1.approval},
        call_options: &options(&1, "day-shift"),
        observe: fn _, _ -> {:error, :different_actor_was_accepted} end,
        observe_error: &actor_denied/2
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

  defp options(state, actor \\ "night-shift"),
    do: [context: %{services: state.services, actor: %{id: actor}}]

  defp opened(state, %{owner: "day-shift", revision: 1, run: run}) do
    with {:ok, %{status: :waiting}} <- snapshot(state, run) do
      {:ok, Map.put(state, :run, run),
       [{"Owner", "day-shift"}, {"Revision", 1}, {"Loom run", run}]}
    end
  end

  defp collect_initial(state, %{reports: [database, gateway]}) do
    with :ok <- await_database_report(state, database, 200),
         {:ok, %{reports: %{"database" => ^database} = reports}} when map_size(reports) == 1 <-
           record(state) do
      {:ok, Map.put(state, :delayed, gateway),
       [
         {"Reports collected", 2},
         {"Reports delivered", 1},
         {"Database report received through topology", true}
       ]}
    else
      result -> {:error, {:initial_reports_failed, result}}
    end
  end

  defp transferred(state, %{owner: "night-shift", revision: 2, receipt: receipt}) do
    with :ok <- AgentServer.remove_topology_member(state.agent, :gateway, 1),
         false <- Process.alive?(state.gateway),
         true <- Process.alive?(state.database),
         {:ok, %{owner: "night-shift", revision: 2, receipt: ^receipt, reports: reports}}
         when map_size(reports) == 0 <- record(state),
         %{handover: [text], writes: []} <- ProviderFixture.snapshot(state.journal),
         true <- String.contains?(text, "night-shift") do
      {:ok, state,
       [
         {"Owner", "night-shift"},
         {"Revision", 2},
         {"Handover message", receipt},
         {"Gateway member retired", true},
         {"Database member still active", true}
       ]}
    else
      result -> {:error, {:unverified_handover, result}}
    end
  end

  defp obsolete(state, %{status: :obsolete, revision: 1}) do
    delayed = state.delayed

    with {:ok, %{obsolete: ^delayed, reports: reports, operation: nil}}
         when map_size(reports) == 0 <- record(state) do
      {:ok, state,
       [
         {"Archived revision", 1},
         {"Archived assessment request", delayed["assessment_request"]},
         {"Current reports", 0}
       ]}
    end
  end

  defp refresh(state) do
    with {:ok, next} <-
           Runtime.start_agent(Specialist,
             id: state.id <> "/gateway-next",
             state: %{component: "gateway"}
           ),
         request = Signal.new!(@collect, %{revision: 2}, source: "/lab/incident"),
         {:ok, %{reports: [database, gateway]}} <-
           Runtime.call(state.agent, request, specialist_options(state, next)),
         :ok <- await_database_report(state, database, 200),
         {:ok, %{status: :current}} <- deliver(state, gateway) do
      {:ok, Map.put(state, :current_gateway, gateway),
       [{"Current revision", 2}, {"Current reports", 2}]}
    end
  end

  defp await_database_report(_state, _database, 0), do: {:error, :database_report_not_received}

  defp await_database_report(state, database, attempts) do
    case record(state) do
      {:ok, %{reports: %{"database" => ^database}}} ->
        :ok

      {:ok, %{reports: reports}} when not is_map_key(reports, "database") ->
        Process.sleep(5)
        await_database_report(state, database, attempts - 1)

      result ->
        {:error, {:unexpected_database_report, result}}
    end
  end

  defp specialist_options(state, gateway) do
    [
      context: %{
        services: state.services,
        specialists: %{"database" => state.database, "gateway" => gateway}
      }
    ]
  end

  defp deliver(state, report),
    do:
      Runtime.call(state.agent, Signal.new!(@report, report, source: "/lab/incident/specialist"))

  defp staged(state, %{owner: "night-shift", revision: 2, digest: digest}) do
    with {:ok, bytes} <- Host.read(state.realm, "/evidence.json"),
         ^digest <- Incident.digest(bytes),
         %{
           "revision" => 2,
           "reports" => [
             %{"revision" => 2, "assessment_request" => database_request},
             %{"revision" => 2, "assessment_request" => gateway_request}
           ]
         } <- Jason.decode!(bytes),
         requests = [database_request, gateway_request, state.delayed["assessment_request"]],
         true <- Enum.all?(requests, &is_binary/1) and length(Enum.uniq(requests)) == 3,
         {:ok, %{status: :waiting, event_log: events}} <- snapshot(state, state.run),
         {:ok, approval} <- approval(state, "night-shift", digest),
         {:ok, old} <- approval(state, "day-shift", digest) do
      {:ok,
       Map.merge(state, %{
         approval: approval,
         old_approval: old,
         digest: digest,
         stage_events: events
       }),
       [
         {"Evidence digest", digest},
         {"Revision", 2},
         {"Current assessment requests", [database_request, gateway_request]}
       ]}
    else
      result -> {:error, {:evidence_mismatch, result}}
    end
  end

  defp replayed_stage(%{digest: digest, stage_events: events} = state, %{
         owner: "night-shift",
         revision: 2,
         digest: digest
       }) do
    with {:ok, %{status: :waiting, event_log: ^events}} <- snapshot(state, state.run),
         {:ok, bytes} <- Host.read(state.realm, "/evidence.json"),
         ^digest <- Incident.digest(bytes) do
      {:ok, state, [{"Original approval wait retained", true}]}
    else
      result -> {:error, {:unexpected_stage_replay, result}}
    end
  end

  defp reject_changed_report(state) do
    gateway = state.current_gateway
    changed = Map.update!(gateway, "archived", &(!&1))
    digest = state.digest

    with {:ok, %{status: :current, revision: 2}} <- deliver(state, gateway),
         {:error, %{details: %{reason: :specialist_report_changed}}} <- deliver(state, changed),
         {:ok, %{reports: %{"gateway" => ^gateway}}} <- record(state),
         {:ok, bytes} <- Host.read(state.realm, "/evidence.json"),
         ^digest <- Incident.digest(bytes) do
      {:ok, state, [{"Evidence digest", digest}, {"Changed report refused", true}]}
    else
      result -> {:error, {:report_replay_mismatch, result}}
    end
  end

  defp reject_future_report(state) do
    delayed = state.delayed
    gateway = state.current_gateway
    future = Map.update!(gateway, "revision", &(&1 + 1))

    with {:error, %{details: %{reason: :future_specialist_report}}} <- deliver(state, future),
         {:ok, %{obsolete: ^delayed, reports: %{"gateway" => ^gateway}}} <- record(state) do
      {:ok, state, [{"Archived revision retained", true}, {"Future report refused", true}]}
    else
      result -> {:error, {:unexpected_future_report_result, result}}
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

  defp actor_denied(state, %{details: %{reason: :incident_approver_mismatch}}) do
    with %{writes: []} <- ProviderFixture.snapshot(state.journal),
         {:ok, %{approved: nil}} <- record(state),
         {:ok, %{status: :waiting}} <- snapshot(state, state.run) do
      {:ok, state, [{"Remediation requests", 0}, {"Approval still waiting", true}]}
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

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    defp reply(%{role: :user, content: [%{text: input}]}) do
      case Jason.decode(input) do
        {:ok,
         %{
           "component" => component,
           "revision" => revision,
           "repo" => repository,
           "archived" => archived
         }} ->
          {:text,
           "Checked #{component} at revision #{revision} using #{repository} (archived: #{archived})."}

        _ ->
          {:error, :expected_specialist_record}
      end
    end

    defp reply(_message), do: {:error, :unexpected_model_request}
  end
end
