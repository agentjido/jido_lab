defmodule Jido.Lab.McpTaskRecovery.Server do
  use Arbor.MCP.Server.Handler, tasks: :store

  alias Arbor.MCP.Server.Runtime
  alias Arbor.MCP.Tasks

  @tool "prepare_report"

  def tool, do: @tool

  @impl true
  def init(args), do: {:ok, Map.new(args)}

  @impl true
  def handle_list_tools(_cursor, state) do
    {:ok,
     [
       %{
         name: @tool,
         description: "Prepare a fixture report after the reader selects a format.",
         inputSchema: %{"type" => "object", "additionalProperties" => false}
       }
     ], state}
  end

  @impl true
  def handle_call_tool(@tool, input, state) do
    with {:ok, service} <- Runtime.service(:tasks),
         {:ok, %{"taskId" => id} = task, ^state} <-
           Tasks.Server.create(@tool, input, state, __task_store_options__()) do
      send(state.caller, {state.run_ref, id, service, Tasks.owner()})
      {:ok, task, state}
    else
      {:error, reason, ^state} -> {:error, reason, state}
      {:error, reason} -> {:error, inspect(reason), state}
    end
  end

  def handle_call_tool(_name, _input, state), do: {:error, "Unknown report tool", state}
end
