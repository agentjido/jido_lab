defmodule Jido.Lab.Journeys.AgentOperations.Connector do
  @moduledoc "Correlates authorized provider receipts with waiting tenant jobs."

  alias Jido.{Connect, Joi, Loom}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Connect.{Connection, Context}
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.HTN.Domain
  alias Jido.Lab.Journeys.AgentOperations.ConnectorJob
  alias Jido.Lab.SQLite
  alias Jido.Lab.SQLite.Repo

  defmodule AcceptReceipt do
    use Jido.Action,
      name: "accept_connector_receipt",
      schema: Jido.Joi.object(%{result: Jido.Joi.map()})

    @impl true
    def run(%{result: result}, _context), do: {:ok, %{accepted: result}}
  end

  defmodule RotateLease do
    use Jido.Action,
      name: "rotate_connector_lease",
      description: "Refresh the connector lease for the approved tenant and waiting operation.",
      schema: Joi.object(%{tenant: Joi.string(), operation: Joi.string()})

    @impl true
    def run(%{tenant: tenant, operation: operation}, %{
          approved_rotation: %{tenant: tenant, operation: operation},
          agent_state: %{rollout_id: id},
          provider: provider
        }) do
      Jido.Lab.Journeys.AgentOperations.Connector.rotate(id, tenant, operation, provider)
    end

    def run(_input, _context), do: {:error, :rotation_scope_changed}
  end

  def rotate_from_view(tenant, operation, %{jido_ai_inference_client: _client} = context) do
    scope = %{tenant: tenant, operation: operation}

    params = %{
      input: Jason.encode!(scope),
      instructions:
        "Request lease rotation for this operator-approved operation and summarize the tool result.",
      tool_policy: %{requirement: :required},
      limits: %{model_calls: 2, tool_rounds: 1, tool_calls: 1, retries: 0}
    }

    with {:ok, %{response: %{status: :completed, tool_attempts: [attempt], request_id: request}}} <-
           Jido.Exec.run(ReAct, params, Map.put(context, :approved_rotation, scope)) do
      {:ok,
       %{request: request, tool: Map.take(attempt, [:tool_call_id, :status, :output, :error])}}
    else
      {:ok, _} -> {:error, :rotation_tool_incomplete}
      {:error, _} = error -> error
    end
  end

  def rotate_from_view(tenant, operation, context),
    do: rotate(context.agent_state.rollout_id, tenant, operation, context.provider)

  def start(id, tenant, provider) do
    SQLite.in_run(id, fn ->
      with {:ok, connection_id} <- connection_id(tenant, provider),
           {:ok, saved} <- Ash.get(ConnectorJob, tenant, not_found_error?: false) do
        case saved do
          nil -> start_job(tenant, connection_id, provider)
          %{connection_id: ^connection_id} -> {:ok, job_receipt(saved)}
          _ -> {:error, :connector_job_connection_changed}
        end
      end
    end)
  end

  defp start_job(tenant, connection_id, provider) do
    with {:ok, %{id: record}} <- fetch(provider) do
      Repo.transact(fn ->
        with {:ok, run} <- open_wait(),
             {:ok, job} <-
               Ash.create(ConnectorJob, %{
                 tenant: tenant,
                 operation: Jido.Id.uuid7(),
                 provider_record: record,
                 connection_id: connection_id,
                 run: run.id
               }) do
          {:ok, job_receipt(job)}
        end
      end)
    end
  end

  defp job_receipt(job),
    do: %{tenant: job.tenant, operation: job.operation, record: job.provider_record, run: job.run}

  def rotate(id, tenant, operation, provider) do
    SQLite.in_run(id, fn ->
      with {:ok, connection_id} <- connection_id(tenant, provider),
           {:ok,
            %{
              operation: ^operation,
              provider_record: record,
              connection_id: ^connection_id,
              receipt: nil
            } = job} <-
             Ash.get(ConnectorJob, tenant),
           {:ok, %{id: ^record}} <- fetch(provider),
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

  defp resume(
         %{status: :paused, wait_points: [%{kind: :external_signal, status: :resolved}]} = run,
         callback
       ) do
    case Loom.snapshot(run).projected_state do
      %{result: ^callback} -> Loom.step(run)
      _ -> {:error, :connector_receipt_changed}
    end
  end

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

  defp connection_id(tenant, %{options: options}) do
    case options[:context] do
      %Context{tenant_id: ^tenant, connection: %Connection{id: id}} -> {:ok, id}
      _ -> {:error, :connector_tenant_mismatch}
    end
  end

  defp fetch(%{options: options, transport: transport}) do
    Transport.with_request_options(transport, fn ->
      Connect.invoke(Connect.GitHub, "github.repo.get", %{owner: "lab", name: "shared"}, options)
    end)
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
