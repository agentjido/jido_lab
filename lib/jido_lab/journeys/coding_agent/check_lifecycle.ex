defmodule Jido.Lab.Journeys.CodingAgent.CheckLifecycle do
  @moduledoc "Starts and cancels a host-approved Shell check and admits results by check ID."

  alias Jido.Joi
  alias Jido.Realm
  alias Jido.Shell.ShellSessionServer

  use Jido.Action,
    name: "manage_check_lifecycle",
    schema:
      Joi.object(%{
        check_id: Joi.string(),
        operation: Joi.enum([:start, :cancel, :complete]),
        exit_status: Joi.integer() |> Joi.optional()
      }),
    output_schema: Joi.object(%{next_state: Joi.map(), receipt: Joi.map()})

  @impl true
  def run(%{check_id: id, operation: :start}, %{agent_state: state, shell_check: check}) do
    with false <- Map.has_key?(state.checks, id),
         {:ok, :accepted} <- ShellSessionServer.run_command(check.session, check.command) do
      change_status(state, id, :running)
    else
      true -> {:error, :check_id_in_use}
      {:error, _} = error -> error
    end
  end

  def run(%{check_id: id, operation: :cancel}, %{agent_state: state, shell_check: check}) do
    with :running <- Map.get(state.checks, id),
         {:ok, :cancelled} <- ShellSessionServer.cancel(check.session) do
      change_status(state, id, :cancelled)
    else
      {:error, _} = error -> error
      _status -> {:error, :check_not_running}
    end
  end

  def run(
        %{check_id: id, operation: :complete, exit_status: exit_status},
        %{agent_state: state, shell_check: check} = context
      ) do
    case Map.get(state.checks, id) do
      :running when exit_status == 0 ->
        with {:ok, _} <- Realm.file(context, :work, :create, check.report, id <> "\n") do
          change_status(state, id, :passed)
        end

      :running ->
        change_status(state, id, :failed)

      status when status in [:cancelled, :passed, :failed] ->
        receipt(state, id, :ignored)

      nil ->
        {:error, :unknown_check}
    end
  end

  def run(_params, _context), do: {:error, :invalid_check_request}

  defp change_status(state, id, status), do: receipt(put_in(state.checks[id], status), id, status)

  defp receipt(state, id, status),
    do: {:ok, %{next_state: state, receipt: %{check_id: id, status: status}}}
end
