defmodule Jido.Lab.Journeys.CodingAgent.CheckLifecycle do
  @moduledoc "Starts and cancels a host-approved Shell check and records observed Shell results."

  alias Jido.Joi
  alias Jido.Realm
  alias Jido.Shell.ShellSessionServer

  use Jido.Action,
    name: "manage_check_lifecycle",
    schema:
      Joi.object(%{
        check_id: Joi.string(),
        operation: Joi.enum([:start, :cancel, :complete])
      }),
    output_schema: Joi.object(%{next_state: Joi.map(), receipt: Joi.map()})

  @impl true
  def run(%{check_id: id, operation: :start}, %{agent_state: state, shell_check: check} = context) do
    with false <- Map.has_key?(state.checks, id),
         :ok <- current_revision(context, check),
         {:ok, :accepted} <- ShellSessionServer.run_command(check.session, check.command) do
      entry =
        check |> Map.take([:session, :report, :path, :revision]) |> Map.put(:status, :running)

      receipt(put_in(state.checks[id], entry), id, :running)
    else
      true -> {:error, :check_id_in_use}
      {:error, _} = error -> error
    end
  end

  def run(%{check_id: id, operation: :cancel}, %{agent_state: state, shell_check: check}) do
    with {:ok, entry} <- bound_check(state, id, check),
         :running <- entry.status,
         {:ok, :cancelled} <- ShellSessionServer.cancel(entry.session) do
      change_status(state, id, :cancelled)
    else
      {:error, _} = error -> error
      _status -> {:error, :check_not_running}
    end
  end

  def run(
        %{check_id: id, operation: :complete},
        %{agent_state: state, shell_check: check} = context
      ) do
    with {:ok, entry} <- bound_check(state, id, check) do
      case entry.status do
        :running ->
          with {:ok, %{current_command: nil}} <- ShellSessionServer.get_state(entry.session),
               {:ok, status} <- observed_result(context, entry, id) do
            record_result(state, context, entry, id, status)
          else
            {:ok, _} -> {:error, :check_still_running}
            {:error, _} = error -> error
          end

        status when status in [:cancelled, :passed, :failed] ->
          receipt(state, id, :ignored)
      end
    end
  end

  def run(_params, _context), do: {:error, :invalid_check_request}

  defp bound_check(state, id, %{session: session, report: report, path: path, revision: revision}) do
    case Map.get(state.checks, id) do
      %{session: ^session, report: ^report, path: ^path, revision: ^revision} = entry ->
        {:ok, entry}

      nil ->
        {:error, :unknown_check}

      _ ->
        {:error, :check_binding_changed}
    end
  end

  defp observed_result(%{shell_result: result}, %{session: session, revision: revision}, id) do
    case result do
      %{session: ^session, check_id: ^id, revision: ^revision, status: status}
      when status in [:passed, :failed] ->
        {:ok, status}

      _ ->
        {:error, :check_result_not_observed}
    end
  end

  defp observed_result(_context, _session, _id), do: {:error, :check_result_not_observed}

  defp record_result(state, context, check, id, :passed) do
    with :ok <- current_revision(context, check),
         {:ok, _} <- Realm.file(context, :work, :create, check.report, id <> "\n") do
      change_status(state, id, :passed)
    end
  end

  defp record_result(state, _context, _check, id, :failed),
    do: change_status(state, id, :failed)

  defp current_revision(context, %{path: path, revision: revision}) do
    case Realm.file(context, :work, :read_revision, path) do
      {:ok, %{revision: ^revision}} -> :ok
      {:ok, _} -> {:error, :check_source_changed}
      {:error, _reason} = error -> error
    end
  end

  defp current_revision(_context, _check), do: {:error, :missing_check_revision}

  defp change_status(state, id, status),
    do: receipt(put_in(state.checks[id].status, status), id, status)

  defp receipt(state, id, status),
    do: {:ok, %{next_state: state, receipt: %{check_id: id, status: status}}}
end
