defmodule Jido.Lab.Journeys.AgentOperations.RotateConnectorLease do
  alias Jido.{AgentServer, Loom, Signal}
  alias Jido.Connect.{Context, Error}
  alias Jido.Lab.{ApprovalPanel, ConnectFixture, Runtime, SQLite}
  alias Jido.Lab.Journeys.AgentOperations.{Agent, ConnectorJob}
  alias Jido.Lab.Scenario.Step
  alias Jidoka.UI
  alias Jidoka.UI.SurfaceCatalog.Basic

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../connector.ex", "../../connector_job.ex"],
    definition: %{
      id: "rotate-connector-lease",
      summary: "Refresh an expired connector lease and match delayed receipts to their tenant.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_connect ash_jido jido_praxis jidoka_ui),
      fixture: "Two tenant credentials and one GitHub repository ID",
      fields: [],
      trace: true,
      inference: :fixture
    }

  @start "ops.connector.start"
  @rotate "ops.connector.rotate"
  @complete "ops.connector.complete"

  defmodule Credentials do
    @behaviour Jido.Connect.CredentialResolver

    @impl true
    def resolve_lease(
          %Context{
            tenant_id: "west",
            actor: %{type: :user, id: "operator"},
            connection: %{id: "west-github", credential_ref: ref},
            metadata: %{store: store}
          },
          "github.repo.get" = operation,
          %{owner: "lab", name: "shared"} = target
        ) do
      Elixir.Agent.get_and_update(store, fn journal ->
        case Map.fetch(journal.credentials, ref) do
          {:ok, lease} ->
            {{:ok, lease}, %{journal | resolutions: [{operation, target} | journal.resolutions]}}

          :error ->
            {denied(), journal}
        end
      end)
    end

    def resolve_lease(_, _, _), do: denied()

    defp denied, do: {:error, Error.auth("Fixture grant absent", reason: :credential_not_granted)}
  end

  @impl true
  def setup(_params) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-rotation-" <> id)
    state = %{id: id, root: root}

    with :ok <- File.mkdir(root),
         {:ok, _} <- ConnectorJob.start(id, Path.join(root, "jobs.sqlite")),
         {:ok, journal} <-
           Elixir.Agent.start_link(
             fn -> %{requests: [], resolutions: [], credentials: %{}} end,
             name: journal_name(id)
           ),
         {:ok, agent} <- Runtime.start_agent(Agent, id: id, state: %{rollout_id: id}) do
      {:ok, Map.merge(state, %{agent: agent, journal: journal})}
    else
      error ->
        close(state)
        error
    end
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    if journal = GenServer.whereis(journal_name(state.id)), do: Elixir.Agent.stop(journal)
    File.rm_rf(state.root)
    :ok
  end

  defp journal_name(id), do: {:global, {__MODULE__, id}}

  @impl true
  def steps do
    [
      {"Start two tenant jobs and hold their receipts", &start_jobs/1},
      %Step{
        label: "Replay the job start on its original connection",
        signal: {@start, %{tenant: "west"}},
        call_options: &[context: %{provider: &1.original}],
        observe: &start_replayed/2
      },
      {"Load the expired lease fixture", &expire/1},
      %Step{
        label: "Reject a new call with the expired lease",
        signal: {@rotate, & &1.approval},
        call_options: &[context: %{provider: &1.original}],
        observe: fn _, _ -> {:error, :expired_lease_was_accepted} end,
        observe_error: &expired/2
      },
      %Step{
        label: "Reject a different connection in the same tenant",
        signal: {@rotate, & &1.approval},
        call_options:
          &[context: %{provider: provider(&1, "west", "west-alternate", connection: "alternate")}],
        observe: fn _, _ -> {:error, :wrong_connection_was_accepted} end,
        observe_error: &wrong_connection/2
      },
      %Step{
        label: "Reject a model tool call for the other tenant",
        signal: {@rotate, & &1.approval},
        call_options: &model_options(&1, __MODULE__.WrongTenant),
        observe: &wrong_tool_scope/2
      },
      %Step{
        label: "Refresh the lease from the matching UI view",
        signal: {@rotate, & &1.approval},
        call_options: &model_options(&1, __MODULE__.RotationFixture),
        observe: &rotated/2
      },
      %Step{
        label: "Reject a callback from the other tenant",
        signal: {@complete, & &1.west},
        call_options: [context: %{callback_tenant: "east"}],
        observe: fn _, _ -> {:error, :wrong_tenant_was_accepted} end,
        observe_error: &wrong_tenant/2
      },
      {"Save the callback before its Loom step runs", &pause_after_callback/1},
      %Step{
        label: "Reject a different receipt for the resolved wait",
        signal: {@complete, &%{&1.west | receipt: "different-receipt"}},
        call_options: [context: %{callback_tenant: "west"}],
        observe: fn _, _ -> {:error, :different_receipt_accepted} end,
        observe_error: &conflicting_receipt/2
      },
      %Step{
        label: "Accept the held callback under its original operation",
        signal: {@complete, & &1.west},
        call_options: [context: %{callback_tenant: "west"}],
        observe: &completed(&1, &2, :completed)
      },
      %Step{
        label: "Replay the held callback",
        signal: {@complete, & &1.west},
        call_options: [context: %{callback_tenant: "west"}],
        observe: &completed(&1, &2, :replayed)
      },
      {"Complete the other tenant's own job", &complete_east/1}
    ]
  end

  defp start_jobs(state) do
    original = provider(state, "west", "west-original")
    other = provider(state, "east", "east-original")

    with {:ok, %{record: 17, run: west_run} = west} <-
           call(state, @start, %{tenant: "west"}, %{provider: original}),
         {:ok, %{record: 17, run: east_run} = east} <-
           call(state, @start, %{tenant: "east"}, %{provider: other}),
         true <- west.operation != east.operation and west_run != east_run,
         {:ok, "west · waiting"} <- view(state, west),
         {:ok, "east · waiting"} <- view(state, east),
         {:ok, approval} <- approval(state.agent, west) do
      {:ok,
       Map.merge(state, %{
         original: original,
         approval: approval,
         west: callback(west),
         east: callback(east),
         west_run: west_run,
         east_run: east_run
       }),
       [
         {"Input signal", @start},
         {"Provider record ID", 17},
         {"West run", west_run},
         {"East run", east_run},
         {"Jobs waiting", 2}
       ]}
    end
  end

  defp expire(state) do
    expired_at = DateTime.add(DateTime.utc_now(), -1, :second)
    state = put_in(state.original.options[:credential_lease].expires_at, expired_at)
    {:ok, Map.put(state, :renewal, renewable_provider(state)), [{"Lease expired", true}]}
  end

  defp start_replayed(state, %{tenant: "west", record: 17, run: run, operation: op}) do
    with true <- run == state.west_run and op == state.west.operation,
         ["west-original", "east-original"] <- requests(state),
         {:ok, %{run: ^run, operation: ^op, receipt: nil}} <- job(state, "west") do
      {:ok, state, [{"Original operation", op}, {"Provider reads", 2}]}
    else
      result -> {:error, {:job_start_replay_changed_operation, result}}
    end
  end

  defp expired(state, %Error.AuthError{reason: :credential_lease_expired}) do
    with ["west-original", "east-original"] <- requests(state),
         {:ok, %{rotated: false, receipt: nil}} <- job(state, "west") do
      {:ok, state, [{"Provider requests", 2}, {"Expired lease reached provider", false}]}
    end
  end

  defp expired(_state, error), do: {:error, error}

  defp wrong_connection(state, %{details: %{reason: :rotation_scope_changed}}) do
    with ["west-original", "east-original"] <- requests(state),
         {:ok, %{connection_id: "west-github", rotated: false}} <- job(state, "west") do
      {:ok, state, [{"Provider requests", 2}, {"Connection", "west-github"}]}
    end
  end

  defp model_options(state, client),
    do: [context: %{provider: state.renewal, jido_ai_inference_client: client}]

  defp wrong_tool_scope(state, %{tool: %{status: :error, error: %{"message" => message}}}) do
    with true <- message =~ "rotation_scope_changed",
         ["west-original", "east-original"] <- requests(state),
         [] <- Elixir.Agent.get(state.journal, & &1.resolutions),
         {:ok, %{rotated: false}} <- job(state, "west"),
         {:ok, %{rotated: false}} <- job(state, "east") do
      {:ok, state, [{"Provider requests", 2}, {"Credential resolutions", 0}]}
    end
  end

  defp rotated(state, %{
         request: request,
         tool: %{
           status: :ok,
           output: %{"tenant" => "west", "run" => run, "operation" => operation},
           tool_call_id: call
         }
       }) do
    with true <- run == state.west_run and operation == state.west.operation,
         [{resolved_operation, %{owner: owner, name: name}}] <-
           Elixir.Agent.get(state.journal, & &1.resolutions),
         ["west-original", "east-original", "west-renewed"] <- requests(state),
         {:ok, %{rotated: true, receipt: nil}} <- job(state, "west"),
         {:ok, "west · waiting"} <- view(state, %{tenant: "west", run: run}) do
      {:ok, state,
       [
         {"Provider requests", 3},
         {"Waiting run", run},
         {"Model request", request},
         {"Tool call", call},
         {"Resolved operation", resolved_operation},
         {"Resolved target", owner <> "/" <> name}
       ]}
    end
  end

  defp wrong_tenant(state, %{details: %{reason: :callback_tenant_mismatch}}) do
    with {:ok, %{receipt: nil}} <- job(state, "west"),
         {:ok, %{receipt: nil}} <- job(state, "east"),
         {:ok, "west · waiting"} <- view(state, %{tenant: "west", run: state.west_run}),
         {:ok, "east · waiting"} <- view(state, %{tenant: "east", run: state.east_run}) do
      {:ok, state, [{"Completed jobs", 0}]}
    end
  end

  defp pause_after_callback(state) do
    SQLite.in_run(state.id, fn ->
      with {:ok, %{wait_points: [%{id: wait}]} = run} <- Loom.Storage.get_run(state.west_run),
           {:ok, %{status: :paused}} <-
             Loom.signal(run, %{
               kind: :external_signal,
               run_id: state.west_run,
               wait_point_id: wait,
               payload: state.west
             }),
           {:ok, %{receipt: nil}} <- Ash.get(ConnectorJob, "west") do
        {:ok, state, [{"Resolved wait", wait}, {"Saved receipt", "Pending"}]}
      end
    end)
  end

  defp conflicting_receipt(state, %{details: %{reason: :connector_receipt_changed}}) do
    with {:ok, %{receipt: nil}} <- job(state, "west"),
         {:ok, "west · paused"} <- view(state, %{tenant: "west", run: state.west_run}) do
      {:ok, state, [{"Different receipt", "Rejected"}, {"Loom status", "Paused"}]}
    end
  end

  defp conflicting_receipt(_state, error), do: {:error, error}

  defp completed(state, %{status: status, receipt: receipt, run: run}, status) do
    with true <- receipt == state.west.receipt and run == state.west_run,
         {:ok, %{receipt: ^receipt}} <- job(state, "west"),
         {:ok, %{receipt: nil}} <- job(state, "east"),
         {:ok, %{event_log: events}} <-
           SQLite.in_run(state.id, fn -> Loom.Storage.get_snapshot(:run, run) end),
         [%{type: :wait_resolved}] <- Enum.filter(events, &(&1.type == :wait_resolved)),
         {:ok, "west · succeeded" = view} <- view(state, %{tenant: "west", run: run}),
         {:ok, "east · waiting"} <- view(state, %{tenant: "east", run: state.east_run}) do
      {:ok, state, [{"West view", view}, {"West receipt", receipt}, {"Completed jobs", 1}]}
    end
  end

  defp complete_east(state) do
    west = state.west.receipt
    east = state.east.receipt

    with {:ok, %{status: :completed, receipt: ^east}} <-
           call(state, @complete, state.east, %{callback_tenant: "east"}),
         {:ok, %{receipt: ^west}} <- job(state, "west"),
         {:ok, %{receipt: ^east}} <- job(state, "east"),
         {:ok, "east · succeeded" = view} <- view(state, %{tenant: "east", run: state.east_run}) do
      {:ok, state, [{"Input signal", @complete}, {"East view", view}, {"Completed jobs", 2}]}
    end
  end

  defp callback(job) do
    Map.take(job, [:tenant, :operation, :record])
    |> Map.put(:receipt, job.tenant <> "-receipt")
  end

  defp approval(agent, job) do
    %{agent_address: address} = AgentServer.snapshot(agent)

    ApprovalPanel.signal(address, %{
      id: "west-connector",
      label: "Refresh the west credential",
      event: @rotate,
      revision: 1,
      input: %{"tenant" => job.tenant, "operation" => job.operation}
    })
  end

  defp call(state, type, data, context) do
    signal = Signal.new!(type, data, source: "/lab/agent-operations")
    Runtime.call(state.agent, signal, context: context)
  end

  defp view(state, %{tenant: tenant, run: run}) do
    with {:ok, %{status: status}} <-
           SQLite.in_run(state.id, fn -> Loom.Storage.get_snapshot(:run, run) end) do
      text = "#{tenant} · #{status}"

      definition =
        UI.define!(
          %{
            name: "connector-job",
            catalog: Basic.catalog().id,
            root: "job",
            nodes: %{"job" => %{component: "text", props: %{"text" => text}}}
          },
          catalog: Basic
        )

      with {:ok, %{data: %{"label" => label}}} <-
             UI.project(definition, %{"label" => text, "run" => run}),
           do: {:ok, label}
    end
  end

  defp job(state, tenant),
    do: SQLite.in_run(state.id, fn -> Ash.get(ConnectorJob, tenant) end)

  defp provider(state, tenant, token, opts \\ []) do
    {connection, opts} = Keyword.pop(opts, :connection, tenant <> "-github")

    options =
      ConnectFixture.github_options(
        connection,
        Keyword.merge(opts, tenant: tenant, token: token)
      )

    %{options: options, transport: [plug: &request(&1, state.journal)]}
  end

  defp renewable_provider(state) do
    %{options: options} = provider = provider(state, "west", "west-renewed")
    ref = "west-renewed-ref"
    lease = Keyword.fetch!(options, :credential_lease)
    Elixir.Agent.update(state.journal, &put_in(&1.credentials[ref], lease))

    context = Keyword.fetch!(options, :context)

    context = %{
      context
      | connection: %{context.connection | credential_ref: ref},
        credential_resolver: Credentials,
        metadata: %{store: state.journal}
    }

    %{provider | options: [context: context]}
  end

  defp requests(state), do: Elixir.Agent.get(state.journal, &Enum.reverse(&1.requests))

  defmodule RotationFixture do
    use Jido.Lab.Inference.Fixture

    def reply(%{role: :user, content: [%{text: input}]}) do
      {:tool, "renew-operation", "rotate_connector_lease", Jason.decode!(input)}
    end

    def reply(%{role: :tool, tool_call_id: "renew-operation"}), do: {:text, "Tool completed."}
  end

  defmodule WrongTenant do
    use Jido.Lab.Inference.Fixture

    def reply(%{role: :user, content: [%{text: input}]}) do
      args = input |> Jason.decode!() |> Map.put("tenant", "east")
      {:tool, "renew-operation", "rotate_connector_lease", args}
    end

    defdelegate reply(message),
      to: Jido.Lab.Journeys.AgentOperations.RotateConnectorLease.RotationFixture
  end

  defp request(%Plug.Conn{method: "GET", request_path: "/repos/lab/shared"} = conn, journal) do
    ["Bearer " <> token] = Plug.Conn.get_req_header(conn, "authorization")
    Elixir.Agent.update(journal, &update_in(&1.requests, fn calls -> [token | calls] end))

    response = %{
      id: 17,
      name: "shared",
      full_name: "lab/shared",
      html_url: "https://github.example.invalid/lab/shared",
      private: true,
      archived: false,
      fork: false
    }

    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(200, Jason.encode!(response))
  end
end
