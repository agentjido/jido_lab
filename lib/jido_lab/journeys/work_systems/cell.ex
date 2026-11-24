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
         id: id <> "/" <> item,
         item: item,
         root: Path.join(root, item),
         signals: profile["signals"],
         role: profile["role"],
         pulse_handlers: %{"purchase" => __MODULE__}
       }}
    end)
  end

  def start(cell, options, cost) do
    signal =
      Jido.Signal.new!("stockroom.purchase.requested", %{cost: cost}, source: "/lab/stockroom")

    Holon.signal(cell, signal, options)
  end

  def recover(id, cells, options) do
    by_id = Map.new(cells, fn {_item, cell} -> {cell.id, cell} end)

    SQLite.in_run(id, fn ->
      Holon.recover(&Map.fetch(by_id, &1), options)
    end)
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
