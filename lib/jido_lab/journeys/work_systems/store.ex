defmodule Jido.Lab.Journeys.WorkSystems.Store do
  @moduledoc "Persists stockroom budget and the two workers' Holon inboxes."

  @behaviour Jido.Holon.Store

  alias Jido.Lab.Journeys.WorkSystems.{Budget, Domain, Entry}
  alias Jido.Lab.SQLite
  alias Jido.Lab.SQLite.Repo
  require Ash.Query

  @schema [
    """
    CREATE TABLE IF NOT EXISTS stockroom_budget (
      id TEXT PRIMARY KEY, amount INTEGER NOT NULL, revision INTEGER NOT NULL
    )
    """,
    """
    CREATE TABLE IF NOT EXISTS stockroom_inbox (
      id TEXT PRIMARY KEY, cell_id TEXT NOT NULL, kind TEXT NOT NULL,
      status TEXT NOT NULL, phase TEXT NOT NULL, cost INTEGER NOT NULL,
      artifact TEXT, supplier_number INTEGER, approval_revision INTEGER,
      quote_revision INTEGER, quote_request TEXT
    )
    """
  ]

  def start(id, database) do
    with {:ok, repo} <- SQLite.start(id, database, @schema) do
      case SQLite.in_run(id, fn -> transaction(fn -> ensure_budget(id) end) end) do
        {:ok, _} ->
          {:ok, repo}

        {:error, _} = error ->
          Supervisor.stop(repo)
          error
      end
    end
  end

  defp ensure_budget(id) do
    case Ash.get(Budget, id, not_found_error?: false) do
      {:ok, nil} -> Ash.create(Budget, %{id: id, amount: 100, revision: 1})
      result -> result
    end
  end

  @impl true
  def enqueue(cell, kind, %{cost: cost, quote_revision: revision, quote_request: request}, _opts) do
    id = cell <> "/purchase"

    SQLite.in_run(scope(cell), fn ->
      with {:ok, entry} <-
             Ash.get(Entry, id, not_found_error?: false),
           {:ok, saved} <-
             create_entry(entry, %{
               id: id,
               cell_id: cell,
               kind: kind,
               cost: cost,
               quote_revision: revision,
               quote_request: request
             }) do
        {:ok, inbox(saved)}
      end
    end)
  end

  defp create_entry(nil, attrs), do: Ash.create(Entry, attrs)
  defp create_entry(%{cost: cost} = entry, %{cost: cost}), do: {:ok, entry}
  defp create_entry(_entry, _attrs), do: {:error, :reservation_conflict}

  @impl true
  def next(cell) do
    SQLite.in_run(scope(cell), fn ->
      Entry
      |> Ash.Query.filter(cell_id == ^cell and status == "queued")
      |> Ash.read_one!()
      |> inbox()
    end)
  end

  @impl true
  def queued_cells do
    Entry
    |> Ash.Query.filter(status == "queued")
    |> Ash.read!()
    |> Enum.map(& &1.cell_id)
  end

  @impl true
  def resolve(entry, result, trace) do
    SQLite.in_run(scope(entry.cell_id), fn ->
      status = if match?({:ok, _}, result), do: "completed", else: "failed"

      with {:ok, saved} <- Ash.get(Entry, entry.id),
           {:ok, saved} <- update(saved, %{status: status}) do
        {:ok, Map.merge(inbox(saved), %{output: result, trace: trace})}
      end
    end)
  end

  def fetch(id), do: fetch(scope(id), id)
  def fetch(stockroom, id), do: SQLite.in_run(stockroom, fn -> Ash.get(Entry, id) end)

  def fetch_reservation(stockroom, cell),
    do:
      SQLite.in_run(stockroom, fn ->
        Ash.get(Entry, cell <> "/purchase", not_found_error?: false)
      end)

  def reserve_artifact(entry, artifact) do
    SQLite.in_run(scope(entry.cell_id), fn ->
      with {:ok, saved} <- Ash.get(Entry, entry.id),
           {:ok, _saved} <- update(saved, %{artifact: artifact}) do
        :ok
      end
    end)
  end

  def authorize(entry) do
    scope = scope(entry.cell_id)

    SQLite.in_run(scope, fn ->
      transaction(fn ->
        with {:ok, %{result: point}} <- Domain.Jido.GetBudget.run(%{id: scope}, %{}),
             {:ok, current} <- Ash.get(Entry, entry.id),
             {:ok, total} <- committed_cost() do
          decide(current, point.amount - total)
        end
      end)
    end)
  end

  defp decide(%{phase: "spent", supplier_number: number}, _available), do: {:ok, {:spent, number}}
  defp decide(%{phase: "authorized"}, _available), do: {:ok, :authorized}

  defp decide(entry, available) do
    phase = if entry.cost <= available, do: "authorized", else: "awaiting_approval"

    with {:ok, _} <- update(entry, %{phase: phase}) do
      {:ok, if(phase == "authorized", do: :authorized, else: :awaiting_approval)}
    end
  end

  def spent(entry, number) do
    SQLite.in_run(scope(entry.cell_id), fn ->
      with {:ok, saved} <- Ash.get(Entry, entry.id) do
        update(saved, %{phase: "spent", supplier_number: number})
      end
    end)
  end

  def lower_budget(id, amount) do
    SQLite.in_run(id, fn ->
      transaction(fn ->
        with {:ok, budget} <- Ash.get(Budget, id),
             {:ok, committed} <- committed_cost(),
             true <- amount >= committed and amount < budget.amount do
          set_budget(budget, amount)
        else
          false -> {:error, :invalid_budget_reduction}
          {:error, _} = error -> error
        end
      end)
    end)
  end

  def approve(id, entry_id, revision) do
    SQLite.in_run(id, fn ->
      transaction(fn ->
        with {:ok, entry} <- Ash.get(Entry, entry_id) do
          approve_entry(id, entry, revision)
        end
      end)
    end)
  end

  defp approve_entry(_id, %{approval_revision: revision, phase: "spent"} = entry, revision),
    do: {:ok, inbox(entry)}

  defp approve_entry(
         _id,
         %{approval_revision: revision, phase: "authorized", status: "queued"} = entry,
         revision
       ),
       do: {:ok, inbox(entry)}

  defp approve_entry(id, %{phase: "awaiting_approval", status: "completed"} = entry, revision) do
    with {:ok, %{revision: ^revision} = budget} <- Ash.get(Budget, id),
         {:ok, committed} <- committed_cost(),
         {:ok, _budget} <- set_budget(budget, max(budget.amount, committed + entry.cost)),
         {:ok, saved} <-
           update(entry, %{phase: "authorized", status: "queued", approval_revision: revision}) do
      {:ok, inbox(saved)}
    else
      {:ok, _} -> {:error, :approval_revision_changed}
      {:error, _} = error -> error
    end
  end

  defp approve_entry(_id, _entry, _revision), do: {:error, :approval_revision_changed}

  def ledger(id) do
    SQLite.in_run(id, fn ->
      with {:ok, budget} <- Ash.get(Budget, id),
           {:ok, entries} <- Ash.read(Entry) do
        spent = Enum.sum(for %{phase: "spent", cost: cost} <- entries, do: cost)

        reserved =
          Enum.sum(
            for %{phase: phase, cost: cost} <- entries,
                phase in ["reserved", "authorized"],
                do: cost
          )

        {:ok,
         %{
           budget: budget.amount,
           revision: budget.revision,
           spent: spent,
           reserved: reserved,
           balance: budget.amount - spent,
           entries: entries
         }}
      end
    end)
  end

  defp set_budget(budget, amount),
    do: Ash.update(budget, %{amount: amount, revision: budget.revision + 1}, action: :update)

  defp committed_cost do
    query = Ash.Query.filter(Entry, phase in ["authorized", "spent"])

    with {:ok, total} <- Ash.sum(query, :cost), do: {:ok, total || 0}
  end

  defp update(entry, attrs), do: Ash.update(entry, attrs, action: :update)

  defp transaction(operation) do
    Repo.transact(operation)
  end

  defp scope(id), do: id |> String.split("/", parts: 2) |> hd()

  defp inbox(nil), do: nil

  defp inbox(entry) do
    entry
    |> Map.take([
      :id,
      :cell_id,
      :status,
      :kind,
      :phase,
      :cost,
      :artifact,
      :supplier_number,
      :quote_revision,
      :quote_request
    ])
    |> Map.merge(%{channel: "purchase", input: entry.kind})
  end
end

defmodule Jido.Lab.Journeys.WorkSystems.Budget do
  alias Jido.Lab.Journeys.WorkSystems.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(Jido.Lab.SQLite.Repo)
    table("stockroom_budget")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:amount, :integer, allow_nil?: false, public?: true)
    attribute(:revision, :integer, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: [:id, :amount, :revision], update: [:amount, :revision]])
  end
end

defmodule Jido.Lab.Journeys.WorkSystems.Entry do
  alias Jido.Lab.Journeys.WorkSystems.Domain

  use Ash.Resource, domain: Domain, data_layer: AshSqlite.DataLayer

  sqlite do
    repo(Jido.Lab.SQLite.Repo)
    table("stockroom_inbox")
  end

  attributes do
    attribute(:id, :string, primary_key?: true, allow_nil?: false, public?: true)
    attribute(:cell_id, :string, allow_nil?: false, public?: true)
    attribute(:kind, :string, allow_nil?: false, public?: true)
    attribute(:status, :string, default: "queued", allow_nil?: false, public?: true)
    attribute(:phase, :string, default: "reserved", allow_nil?: false, public?: true)
    attribute(:cost, :integer, allow_nil?: false, public?: true)
    attribute(:artifact, :string, public?: true)
    attribute(:supplier_number, :integer, public?: true)
    attribute(:approval_revision, :integer, public?: true)
    attribute(:quote_revision, :integer, public?: true)
    attribute(:quote_request, :string, public?: true)
  end

  actions do
    defaults([
      :read,
      create: [:id, :cell_id, :kind, :cost, :quote_revision, :quote_request],
      update: [:status, :phase, :artifact, :supplier_number, :approval_revision]
    ])
  end
end

defmodule Jido.Lab.Journeys.WorkSystems.Domain do
  use Ash.Domain, otp_app: :jido_lab, extensions: [AshJido]

  resources do
    resource Jido.Lab.Journeys.WorkSystems.Budget do
      define(:get_budget, action: :read, get_by: [:id])
    end

    resource(Jido.Lab.Journeys.WorkSystems.Entry)
  end

  jido do
    expose(:get_budget)
  end
end
