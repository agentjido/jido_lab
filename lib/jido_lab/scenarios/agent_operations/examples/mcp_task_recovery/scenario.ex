defmodule Jido.Lab.McpTaskRecovery do
  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../mcp_task.ex", "../../report_server.ex"]

  alias Jido.Lab.TurnMemory.IncidentAgent

  alias Arbor.MCP.{Client, Tasks}
  alias Arbor.MCP.Server, as: McpServer
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias __MODULE__.Server, as: ReportServer

  @format "brief"
  @source "https://mastra.ai/blog/introducing-mcp-tasks"

  @impl true
  def definition do
    %{
      id: "mcp-task-recovery",
      primary_agent: %{
        module: IncidentAgent,
        file: "agent.ex",
        focus: ~s(route "lab.mcp_task.pause")
      },
      summary: "Resume the same MCP task after its Jido worker stops while waiting for input.",
      packages: ~w(jido arbor_mcp),
      fixture: "BEAM-local MCP transport, node-local task store, and scripted evidence review",
      source_url: @source
    }
  end

  @impl true
  def steps, do: [{"Stop the waiting worker and resume the same task ID", &prove/1}]

  def exercise(format \\ @format) do
    run_ref = make_ref()
    capabilities = Tasks.Extension.put_capability(%{"elicitation" => %{"form" => %{}}})

    with {:ok, server} <-
           McpServer.start_link(
             handler: ReportServer,
             handler_args: [caller: self(), run_ref: run_ref],
             transport: :beam,
             protocol_mode: :prefer_modern
           ) do
      try do
        case Client.with_connection(
               {:beam, server: server},
               [
                 protocol_version: "2026-07-28",
                 protocol_mode: :prefer_modern,
                 capabilities: capabilities
               ],
               &recover(&1, run_ref, format)
             ) do
          {:ok, result} -> result
          {:error, _reason} = error -> error
        end
      after
        :ok = McpServer.stop(server)
      end
    end
  end

  defp recover(client, run_ref, format) do
    worker_id = Jido.Id.uuid7()

    with {:ok, %{"resultType" => "task", "taskId" => id} = created} <-
           Client.call_tool(client, ReportServer.tool(), %{}, format: :map),
         {:ok, options} <- task_options(run_ref, id),
         {:ok, old_worker, paused} <- pause(worker_id, client, id, options),
         false <- Process.alive?(old_worker),
         {:ok, ^paused} <- Client.get_task(client, id),
         {:ok, _result} <- Client.update_task(client, id, input("unknown-request", format)),
         {:ok, ^paused} <- Client.get_task(client, id),
         {:ok, %{worker: new_worker} = after_restart} <-
           resume(worker_id, client, id, options, format),
         false <- old_worker == new_worker do
      {:ok, Map.merge(after_restart, %{created: created, paused: paused, old_worker: old_worker})}
    else
      other -> {:error, {:unexpected_task_recovery, other}}
    end
  end

  defp task_options(run_ref, id) do
    receive do
      {^run_ref, ^id, service, owner} -> {:ok, [service: service, owner: owner, notify: false]}
    after
      2_000 -> {:error, :missing_task_authority}
    end
  end

  defp pause(worker_id, client, id, options) do
    Runtime.with_agent(
      IncidentAgent,
      fn worker ->
        with {:ok, %{status: :input_required, id: ^id}} <-
               call(worker, IncidentAgent.pause_signal!(%{id: id}), options),
             {:ok, %{"taskId" => ^id, "status" => "input_required"} = paused} <-
               Client.get_task(client, id) do
          {:ok, worker, paused}
        end
      end,
      id: worker_id
    )
  end

  defp resume(worker_id, client, id, options, format) do
    signal = IncidentAgent.resume_signal!(%{id: id})

    Runtime.with_agent(
      IncidentAgent,
      fn worker ->
        with {:ok, %{status: :input_required, id: ^id}} <- call(worker, signal, options),
             {:ok, _result} <- Client.update_task(client, id, input("format", format)),
             {:ok, %{"status" => "working", "taskId" => ^id}} <- Client.get_task(client, id),
             {:ok, %{status: status, id: ^id}} <- call(worker, signal, options),
             {:ok, %{"taskId" => ^id} = finished} <- Client.get_task(client, id),
             :ok <- replay(worker, signal, client, finished, options, status) do
          {:ok, %{worker: worker, finished: finished}}
        end
      end,
      id: worker_id
    )
  end

  defp replay(
         worker,
         signal,
         client,
         %{"taskId" => id, "result" => result} = saved,
         options,
         :completed
       ) do
    with {:ok, _result} <- Client.update_task(client, id, input("format", "detailed")),
         {:ok, %{status: :replay, id: ^id, result: ^result}} <- call(worker, signal, options),
         {:ok, ^saved} <- Client.get_task(client, id) do
      :ok
    end
  end

  defp replay(_worker, _signal, _client, %{"status" => "failed"}, _options, :failed), do: :ok

  defp input(request, format) do
    %{request => %{"result" => %{"action" => "accept", "content" => %{"format" => format}}}}
  end

  defp call(worker, signal, options) do
    case Jido.AgentServer.call(worker, signal, context: %{task_options: options}) do
      {:ok, %{status: :committed, reply: %{data: data}}} -> {:ok, data}
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      {:error, _reason} = error -> error
    end
  end

  defp prove(state) do
    with {:ok,
          %{
            created: %{"taskId" => id},
            paused: %{"taskId" => id, "status" => "input_required"},
            finished: %{
              "taskId" => id,
              "status" => "completed",
              "result" => %{"content" => [%{"text" => text}]}
            }
          }} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the task ID before and after the worker restart and the final report.",
             %{paused_task: id, completed_task: id, report: text},
             "The replacement worker completed the same task after input."
           ) do
      {:ok, state,
       [
         {"MCP task ID", id},
         {"Before restart", "Waiting for a report format"},
         {"After restart", "Completed under the same task ID"},
         {"Report after replay", text},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_task_evidence, other}}
    end
  end
end
