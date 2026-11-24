defmodule Jido.Lab.Journeys.AgentOperations.RotateConnectorLease do
  alias Jido.{AgentServer, Loom, Signal, UI}
  alias Jido.Lab.{ApprovalPanel, ConnectFixture, Runtime, SQLite}
  alias Jido.Lab.Journeys.AgentOperations.{Agent, ConnectorJob}
  alias Jido.Lab.Scenario.Step
  alias Jido.UI.Catalog.Basic

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../connector.ex", "../../connector_job.ex"],
    definition: %{
      id: "rotate-connector-lease",
      summary: "Refresh an expired connector lease and match delayed receipts to their tenant.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_connect ash_jido jido_praxis jido_ui),
      fixture: "Two tenant credentials and one GitHub repository ID",
      fields: [],
      trace: true
    }

  @start "ops.connector.start"
  @rotate "ops.connector.rotate"
  @complete "ops.connector.complete"

  @impl true
  def setup(_params) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-rotation-" <> id)
    state = %{id: id, root: root}

    with :ok <- File.mkdir(root),
         {:ok, _} <- ConnectorJob.start(id, Path.join(root, "jobs.sqlite")),
         {:ok, journal} <- Elixir.Agent.start_link(fn -> [] end, name: journal_name(id)),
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
      {"Let the original lease expire", &expire/1},
      %Step{
        label: "Reject a new call with the expired lease",
        signal: {@rotate, & &1.approval},
        call_options: &[context: %{provider: &1.original}],
        observe: fn _, _ -> {:error, :expired_lease_was_accepted} end,
        observe_error: &expired/2
      },
      %Step{
        label: "Refresh the lease from the matching UI view",
        signal: {@rotate, & &1.approval},
        call_options: &[context: %{provider: provider(&1, "west", "west-renewed")}],
        observe: &rotated/2
      },
      %Step{
        label: "Reject a callback from the other tenant",
        signal: {@complete, & &1.west},
        call_options: [context: %{callback_tenant: "east"}],
        observe: fn _, _ -> {:error, :wrong_tenant_was_accepted} end,
        observe_error: &wrong_tenant/2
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
    expires_at = DateTime.add(DateTime.utc_now(), 2000, :millisecond)
    original = provider(state, "west", "west-original", expires_at: expires_at)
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
         expires_at: expires_at,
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
    wait = max(0, DateTime.diff(state.expires_at, DateTime.utc_now(), :millisecond) + 5)
    Process.sleep(wait)

    {:ok, state, [{"Lease expired", true}]}
  end

  defp expired(state, error) do
    with true <- inspect(error) =~ "credential_lease_expired",
         ["west-original", "east-original"] <- requests(state),
         {:ok, %{rotated: false, receipt: nil}} <- job(state, "west") do
      {:ok, state, [{"Provider requests", 2}, {"Expired lease reached provider", false}]}
    end
  end

  defp rotated(state, %{tenant: "west", run: run, operation: operation}) do
    with true <- run == state.west_run and operation == state.west.operation,
         ["west-original", "east-original", "west-renewed"] <- requests(state),
         {:ok, %{rotated: true, receipt: nil}} <- job(state, "west"),
         {:ok, "west · waiting"} <- view(state, %{tenant: "west", run: run}) do
      {:ok, state, [{"Provider requests", 3}, {"Waiting run", run}]}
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

  defp completed(state, %{status: status, receipt: receipt, run: run}, status) do
    with true <- receipt == state.west.receipt and run == state.west_run,
         {:ok, %{receipt: ^receipt}} <- job(state, "west"),
         {:ok, %{receipt: nil}} <- job(state, "east"),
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
    options =
      ConnectFixture.github_options(
        tenant <> "-github",
        Keyword.merge(opts, tenant: tenant, token: token)
      )

    %{options: options, transport: [plug: &request(&1, state.journal)]}
  end

  defp requests(state), do: Elixir.Agent.get(state.journal, &Enum.reverse/1)

  defp request(%Plug.Conn{method: "GET", request_path: "/repos/lab/shared"} = conn, journal) do
    ["Bearer " <> token] = Plug.Conn.get_req_header(conn, "authorization")
    Elixir.Agent.update(journal, &[token | &1])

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
