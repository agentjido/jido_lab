defmodule Jido.Lab.Journeys.AgentOperations.Connector do
  @moduledoc "Correlates authorized provider receipts with waiting tenant jobs."

  alias Jido.{Connect, Loom}
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.HTN.Domain
  alias Jido.Lab.Journeys.AgentOperations.ConnectorJob
  alias Jido.Lab.SQLite

  defmodule AcceptReceipt do
    use Jido.Action,
      name: "accept_connector_receipt",
      schema: Jido.Joi.object(%{result: Jido.Joi.map()})

    @impl true
    def run(%{result: result}, _context), do: {:ok, %{accepted: result}}
  end

  def start(id, tenant, provider) do
    SQLite.in_run(id, fn ->
      with {:ok, %{id: record}} <- fetch(tenant, provider),
           {:ok, run} <- open_wait(),
           operation = Jido.Id.uuid7(),
           {:ok, _job} <-
             Ash.create(ConnectorJob, %{
               tenant: tenant,
               operation: operation,
               provider_record: record,
               run: run.id
             }) do
        {:ok, %{tenant: tenant, operation: operation, record: record, run: run.id}}
      end
    end)
  end

  def rotate(id, tenant, operation, provider) do
    SQLite.in_run(id, fn ->
      with {:ok, %{operation: ^operation, provider_record: record, receipt: nil} = job} <-
             Ash.get(ConnectorJob, tenant),
           {:ok, %{id: ^record}} <- fetch(tenant, provider),
           {:ok, _} <- Ash.update(job, %{rotated: true}) do
        {:ok, %{tenant: tenant, operation: operation, run: job.run}}
      else
        {:error, _} = error -> error
        _ -> {:error, :rotation_scope_changed}
      end
    end)
  end

  def complete(id, verified_tenant, %{tenant: verified_tenant} = callback) do
    SQLite.in_run(id, fn ->
      with {:ok, job} <- Ash.get(ConnectorJob, verified_tenant),
           :ok <- match_job(job, callback) do
        accept(job, callback)
      end
    end)
  end

  def complete(_id, _verified_tenant, _callback), do: {:error, :callback_tenant_mismatch}

  defp match_job(%{operation: operation, provider_record: record}, %{
         operation: operation,
         record: record
       }),
       do: :ok

  defp match_job(_job, _callback), do: {:error, :callback_operation_mismatch}

  defp accept(%{receipt: receipt, run: run}, %{receipt: receipt}),
    do: {:ok, %{status: :replayed, receipt: receipt, run: run}}

  defp accept(%{receipt: nil} = job, callback) do
    with {:ok, run} <- Loom.Storage.get_run(job.run),
         {:ok, completed} <- resume(run, callback),
         %{accepted: ^callback} <- Loom.snapshot(completed).projected_state,
         {:ok, _} <- Ash.update(job, %{receipt: callback.receipt}) do
      {:ok, %{status: :completed, receipt: callback.receipt, run: job.run}}
    else
      {:error, _} = error -> error
      _ -> {:error, :receipt_not_accepted}
    end
  end

  defp accept(_job, _callback), do: {:error, :receipt_already_recorded}

  defp resume(%{status: :succeeded} = run, _callback), do: {:ok, run}

  defp resume(run, callback) do
    with %{wait_points: [%{kind: :external_signal, status: :open, id: wait}]} <- run,
         {:ok, signaled} <-
           Loom.signal(run, %{
             kind: :external_signal,
             run_id: run.id,
             wait_point_id: wait,
             payload: callback
           }),
         {:ok, %{status: :succeeded}} = result <- Loom.step(signaled) do
      result
    else
      {:error, _} = error -> error
      _ -> {:error, :connector_run_not_waiting}
    end
  end

  defp fetch(tenant, %{options: options, transport: transport}) do
    case options[:context] do
      %{tenant_id: ^tenant} ->
        Transport.with_request_options(transport, fn ->
          Connect.invoke(
            Connect.GitHub,
            "github.repo.get",
            %{owner: "lab", name: "shared"},
            options
          )
        end)

      _ ->
        {:error, :connector_tenant_mismatch}
    end
  end

  defp open_wait do
    with {:ok, domain} <-
           "Connector operation"
           |> Domain.new()
           |> Domain.compound("operation", methods: [%{name: "correlate", subtasks: ["accept"]}])
           |> Domain.primitive("accept", {AcceptReceipt, []})
           |> Domain.allow("AcceptReceipt", AcceptReceipt)
           |> Domain.root("operation")
           |> Domain.build(),
         {:ok, definition} <- Loom.compile(domain),
         {:ok, run} <- Loom.start_run(definition, %{}) do
      Loom.open_wait(run, %{kind: :external_signal, payload: %{state_key: :result}})
    end
  end
end
