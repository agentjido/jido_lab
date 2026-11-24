defmodule Jido.Lab.Journeys.WorkSystems.Cell do
  @moduledoc "A recoverable Holon worker that records evidence before authorizing a purchase."

  use Jido.Holon, name: "lab_stockroom_worker"
  @behaviour Jido.Holon.Pulse

  alias Jido.{Connect, Holon}
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.Journeys.WorkSystems.Store
  alias Jido.Lab.SQLite
  alias Jido.Realm.Host

  holon do
    role("stockroom/ROLE.md")
    signals(%{"stockroom.purchase.requested" => "purchase"})
  end

  def cells(%{id: id, root: root}) do
    {:ok, profile} = Holon.profile(definition())

    Map.new(["bearings", "belts"], fn item ->
      {item,
       %{
         id: cell_id(id, item),
         item: item,
         root: Path.join(root, item),
         signals: profile["signals"],
         role: profile["role"],
         pulse_handlers: %{"purchase" => __MODULE__}
       }}
    end)
  end

  def reserve(stockroom, item, cost, %{cells: cells, options: options}) do
    expected_id = cell_id(stockroom, item)

    case Map.get(cells, item) do
      %{id: ^expected_id, item: ^item} = cell ->
        signal =
          Jido.Signal.new!("stockroom.purchase.requested", %{cost: cost},
            source: "/lab/stockroom"
          )

        Holon.signal(cell, signal, options)

      _ ->
        {:error, :stockroom_cell_changed}
    end
  end

  defp cell_id(stockroom, item), do: stockroom <> "/" <> item

  def recover(stockroom, cells, options) do
    by_id =
      for {item, %{id: id, item: item} = cell} <- cells,
          id == cell_id(stockroom, item),
          into: %{},
          do: {id, cell}

    queued = SQLite.in_run(stockroom, &Store.queued_cells/0)
    resolved = Enum.map(queued, &Map.get(by_id, &1))

    if Enum.any?(resolved, &is_nil/1) do
      {:error, :unknown_cell}
    else
      results = Enum.map(resolved, &Holon.activate(&1, options))

      if Enum.all?(results, &match?({:ok, _pid}, &1)),
        do: {:ok, %{queued_cells: length(results)}},
        else: {:error, :cell_recovery_failed}
    end
  end

  @impl true
  def run(cell, %{realm: realm, gate: gate, supplier: supplier}, entry) do
    with {:ok, artifact, reused?} <- record_artifact(cell, realm, entry),
         :ok <- gate.(entry, artifact, reused?),
         {:ok, decision} <- Store.authorize(entry),
         {:ok, result} <- dispatch(decision, entry, supplier) do
      {{:ok, result}, %{artifact: artifact, reused: reused?}}
    else
      {:error, reason} -> {{:error, reason}, %{}}
    end
  end

  defp record_artifact(cell, realm, %{artifact: nil} = entry) do
    contents = Jason.encode!(%{entry: entry.id, item: cell.item, cost: entry.cost})

    with :ok <- Host.write(realm, "/request.json", contents),
         :ok <- Store.reserve_artifact(entry, digest(contents)) do
      {:ok, digest(contents), false}
    end
  end

  defp record_artifact(_cell, realm, %{artifact: artifact}) do
    with {:ok, contents} <- Host.read(realm, "/request.json"),
         ^artifact <- digest(contents) do
      {:ok, artifact, true}
    else
      _ -> {:error, :artifact_changed}
    end
  end

  defp dispatch(:awaiting_approval, _entry, _supplier), do: {:ok, :awaiting_approval}
  defp dispatch({:spent, number}, _entry, _supplier), do: {:ok, number}

  defp dispatch(:authorized, entry, supplier) do
    params = %{
      repo: supplier.repo,
      title: "Stockroom purchase request",
      body: Jason.encode!(%{reservation: entry.id, cost: entry.cost})
    }

    with {:ok, %{number: number}} <-
           Transport.with_request_options(supplier.transport, fn ->
             Connect.invoke(Connect.GitHub, "github.issue.create", params, supplier.options)
           end),
         {:ok, _entry} <- Store.spent(entry, number) do
      {:ok, number}
    end
  end

  def digest(contents), do: :crypto.hash(:sha256, contents) |> Base.encode16(case: :lower)
end
