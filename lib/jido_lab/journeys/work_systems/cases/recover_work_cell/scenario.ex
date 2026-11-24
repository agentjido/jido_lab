defmodule Jido.Lab.Journeys.WorkSystems.RecoverWorkCell do
  alias Jido.Lab.{ApprovalPanel, Runtime, SQLite}
  alias Jido.Lab.Journeys.WorkSystems.{Agent, Cell, Store, SupplierFixture}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Host

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../cell.ex", "../../store.ex", "../../supplier_fixture.ex"],
    definition: %{
      id: "recover-stockroom-cell",
      summary: "Recover the same Holon entry and apply a new budget before supplier dispatch.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_praxis ash_jido jido_realm jido_connect jido_ui),
      fixture: "Two stockroom workers, local Realm files, SQLite, and a fixture supplier",
      fields: [],
      trace: true
    }

  @cells Jido.Lab.Journeys.WorkSystems.Cells

  @impl true
  def setup(_inputs) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-stockroom-" <> id)

    with :ok <- File.mkdir(root) do
      case start(%{id: id, root: root, supervisor: nil, journal: nil, observer: nil}) do
        {:ok, _state} = ready -> ready
        {:error, _} = error -> error
      end
    end
  end

  defp start(state) do
    case Supervisor.start_link(
           [
             Supervisor.child_spec({DynamicSupervisor, strategy: :one_for_one}, id: :workers),
             Supervisor.child_spec({Elixir.Agent, fn -> [] end}, id: :journal),
             Supervisor.child_spec({Elixir.Agent, fn -> %{} end}, id: :observer)
           ],
           strategy: :one_for_one
         ) do
      {:ok, supervisor} ->
        pids = Map.new(Supervisor.which_children(supervisor), fn {id, pid, _, _} -> {id, pid} end)

        setup_agent(
          %{state | supervisor: supervisor, journal: pids.journal, observer: pids.observer},
          pids.workers
        )

      {:error, _} = error ->
        close(state)
        error
    end
  end

  defp setup_agent(state, workers) do
    cells = Cell.cells(state)
    supplier = SupplierFixture.connection(state.journal)

    with :ok <- make_realms(cells),
         {:ok, _repo} <- Store.start(state.id, Path.join(state.root, "stockroom.sqlite")),
         {:ok, agent} <- Runtime.start_agent(Agent, id: state.id, state: %{stockroom: state.id}) do
      options = [
        store: Store,
        registry: @cells,
        supervisor: workers,
        bus_prefix: "lab-stockroom/",
        open_workspace: &open_workspace(&1, supplier, state.observer)
      ]

      {:ok,
       Map.merge(state, %{
         agent: agent,
         workers: workers,
         services: %{cells: cells, options: options}
       })}
    else
      {:error, _} = error ->
        close(state)
        error
    end
  end

  defp make_realms(cells) do
    Enum.reduce_while(cells, :ok, fn {_item, cell}, :ok ->
      case File.mkdir(cell.root) do
        :ok -> {:cont, :ok}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp open_workspace(cell, supplier, observer) do
    with {:ok, realm} <-
           Host.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: cell.root]) do
      gate = fn entry, artifact, reused? ->
        current = %{pid: self(), artifact: artifact, reused: reused?}

        Elixir.Agent.update(observer, &Map.put(&1, entry.id, current))

        if reused? do
          :ok
        else
          receive do
            {:proceed, id} when id == entry.id -> :ok
          after
            10_000 -> {:error, :fixture_gate_timeout}
          end
        end
      end

      {:ok, %{realm: realm, supplier: supplier, gate: gate}}
    end
  end

  @impl true
  def steps do
    [
      reservation("bearings", 40),
      reservation("belts", 60),
      {"Stop the bearings worker after its Realm write", &stop_worker/1},
      %Step{
        label: "Reduce the budget to 60",
        signal: {"stockroom.budget.reduce", %{limit: 60}},
        observe: &reduced/2
      },
      %Step{
        label: "Recover the interrupted worker",
        signal: {"stockroom.recover", %{}},
        call_options: &options/1,
        observe: &recovered/2
      },
      {"Wait for the updated budget approval", &wait_for_approval/1},
      %Step{
        label: "Approve the current budget revision",
        signal: {"stockroom.budget.approve", & &1.approval},
        call_options: &options/1,
        observe: &approved/2
      },
      %Step{
        label: "Replay the belts reservation",
        signal: {"stockroom.reserve", %{item: "belts", cost: 60}},
        call_options: &options/1,
        observe: &replayed/2
      },
      {"Verify the ledger and supplier requests", &final_evidence/1}
    ]
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    if state.supervisor, do: Supervisor.stop(state.supervisor)
    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    File.rm_rf(state.root)
    :ok
  end

  defp options(state), do: [context: %{stockroom_services: state.services}]

  defp reservation(item, cost) do
    %Step{
      label: "Reserve #{item}",
      signal: {"stockroom.reserve", %{item: item, cost: cost}},
      call_options: &options/1,
      observe: &reserved(&1, &2, item)
    }
  end

  defp reserved(state, %{id: id, status: "queued", cost: cost}, item) do
    with {:ok, %{pid: pid, reused: false, artifact: digest}} <-
           await(fn -> artifact_event(state, id, false) end),
         {:ok, %{id: ^id, cost: ^cost, artifact: ^digest, phase: "reserved"}} <- Store.fetch(id),
         {:ok, ^digest} <- realm_digest(state, item) do
      reservation = %{id: id, pid: pid, digest: digest}

      {:ok, Map.put(state, item, reservation),
       [{"Inbox entry", id}, {"Reserved cost", cost}, {"Artifact", digest}]}
    else
      result -> {:error, {:reservation_missing, result}}
    end
  end

  defp stop_worker(%{"bearings" => worker} = state) do
    with :ok <- DynamicSupervisor.terminate_child(state.workers, worker.pid),
         false <- Process.alive?(worker.pid),
         {:ok, %{status: "queued", phase: "reserved"}} <- Store.fetch(worker.id),
         [] <- requests(state) do
      {:ok, state, [{"Stopped entry", worker.id}, {"Supplier requests", 0}]}
    else
      result -> {:error, {:worker_must_stop_before_dispatch, result}}
    end
  end

  defp reduced(state, %{amount: 60, revision: revision}) do
    with {:ok, %{budget: 60, revision: ^revision, spent: 0, reserved: 100}} <-
           Store.ledger(state.id) do
      {:ok, state,
       [{"Budget limit", 60}, {"Pending reservations", 100}, {"Budget revision", revision}]}
    else
      result -> {:error, {:unexpected_budget, result}}
    end
  end

  defp recovered(state, %{queued_cells: 2}) do
    worker = state["bearings"]

    with {:ok, %{pid: new, artifact: digest}} when new != worker.pid and digest == worker.digest <-
           await(fn -> artifact_event(state, worker.id, true) end),
         {:ok, %{supplier_number: 1, artifact: ^digest}} <- completed(worker.id, "spent"),
         {:ok, ^digest} <- realm_digest(state, "bearings") do
      {:ok, state,
       [{"Inbox entry", worker.id}, {"Recovered artifact", digest}, {"Purchase request", 1}]}
    else
      result -> {:error, {:unexpected_recovery, result}}
    end
  end

  defp wait_for_approval(state) do
    worker = state["belts"]
    send(worker.pid, {:proceed, worker.id})

    with {:ok, _entry} <- completed(worker.id, "awaiting_approval"),
         {:ok, %{budget: 60, spent: 40, balance: 20, revision: revision}} <-
           Store.ledger(state.id),
         [_] <- requests(state),
         {:ok, signal} <- approval(state.agent, worker.id, revision) do
      {:ok, Map.put(state, :approval, signal),
       [
         {"Approval for entry", worker.id},
         {"Budget revision", revision},
         {"Supplier requests", 1}
       ]}
    else
      result -> {:error, {:missing_budget_gate, result}}
    end
  end

  defp approved(%{"belts" => %{id: id}} = state, %{entry: id}) do
    with {:ok, %{supplier_number: 2}} <- completed(id, "spent") do
      {:ok, state, [{"Approved entry", id}, {"Purchase request", 2}]}
    end
  end

  defp replayed(state, %{id: id, phase: "spent", supplier_number: 2}) do
    if id == state["belts"].id do
      {:ok, state, [{"Replayed entry", id}, {"Purchase request", 2}]}
    else
      {:error, :unexpected_replay}
    end
  end

  defp final_evidence(state) do
    bearings = state["bearings"].id
    belts = state["belts"].id

    with {:ok, %{budget: 100, spent: 100, reserved: 0, balance: 0, entries: [_, _]}} <-
           Store.ledger(state.id),
         [
           %{"reservation" => ^bearings, "cost" => 40, "number" => 1},
           %{"reservation" => ^belts, "cost" => 60, "number" => 2}
         ] <- requests(state) do
      {:ok, state,
       [{"Bearings cost", 40}, {"Belts cost", 60}, {"Balance", 0}, {"Supplier requests", 2}]}
    else
      result -> {:error, {:unbalanced_stockroom, result}}
    end
  end

  defp approval(agent, entry, revision) do
    %{agent_address: owner} = Jido.AgentServer.snapshot(agent)

    ApprovalPanel.signal(owner, %{
      id: "stockroom-budget",
      event: "stockroom.budget.approve",
      revision: revision,
      label: "Approve budget for belts",
      input: %{"entry" => entry, "revision" => revision}
    })
  end

  defp completed(id, phase) do
    await(fn ->
      case Store.fetch(id) do
        {:ok, %{status: "completed", phase: ^phase} = entry} -> {:ok, entry}
        {:ok, %{status: "failed"} = entry} -> {:error, {:worker_failed, entry}}
        _ -> :pending
      end
    end)
  end

  defp artifact_event(state, id, reused?) do
    case Elixir.Agent.get(state.observer, & &1[id]) do
      %{reused: ^reused?} = observation -> {:ok, observation}
      _ -> :pending
    end
  end

  defp realm_digest(state, item) do
    with {:ok, realm} <-
           Host.open(
             adapter: Jido.VFS.Adapter.Local,
             adapter_opts: [prefix: state.services.cells[item].root]
           ) do
      try do
        with {:ok, contents} <- Host.read(realm, "/request.json"),
             do: {:ok, Cell.digest(contents)}
      after
        Host.close(realm)
      end
    end
  end

  defp requests(state), do: Elixir.Agent.get(state.journal, & &1)

  defp await(observe), do: await(observe, System.monotonic_time(:millisecond) + 4_000)

  defp await(observe, deadline) do
    case observe.() do
      :pending ->
        if System.monotonic_time(:millisecond) < deadline do
          Process.sleep(10)
          await(observe, deadline)
        else
          {:error, :observation_timeout}
        end

      result ->
        result
    end
  end
end
