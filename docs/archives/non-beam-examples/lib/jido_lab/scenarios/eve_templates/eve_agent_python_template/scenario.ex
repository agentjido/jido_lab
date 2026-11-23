defmodule Jido.Lab.EveTemplates.EveAgentPythonTemplate do
  use Jido.Lab.Scenario, sources: ["task_service.py"]

  alias Jido.Lab.Runtime
  alias __MODULE__.{ScriptedClient, Service, TaskAgent}

  @input "Create a task to renew the domain on December 2, 2026."

  @impl true
  def definition do
    %{
      id: "eve-agent-python-template",
      summary: "Retry an interrupted Python task write and confirm the stored task ID.",
      packages: ~w(jido jido_ai jido_action),
      fixture: "Python HTTP and SQLite fixture with scripted ReAct tool calls",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-agent-python-template"
    }
  end

  @impl true
  def steps, do: [{"Retry the interrupted task write and read the stored record", &prove/1}]

  def exercise do
    Service.with_server(fn service ->
      Runtime.with_agent(TaskAgent, &run(&1, service))
    end)
  end

  defp run(agent, service) do
    key = Jido.Id.uuid7()
    signal = TaskAgent.request_signal!(%{input: @input})
    context = %{jido_ai_inference_client: ScriptedClient, service: service, request_key: key}

    with {:ok, %{status: :committed, reply: %{data: %{status: :completed} = response}}} <-
           Jido.AgentServer.call(agent, signal,
             context: context,
             timeout: 10_000
           ),
         {:ok, %{"tasks" => tasks}} <- Service.list(service),
         {:ok, %{"creates" => attempts}} <- Service.journal(service) do
      {:ok, %{response: response, tasks: tasks, attempts: attempts, key: key}}
    else
      other -> {:error, {:unexpected_python_task_run, other}}
    end
  end

  defp prove(state) do
    with {:ok, %{response: response, tasks: [task], attempts: [first, retry], key: key}} <-
           exercise(),
         %{"id" => id, "title" => title, "due_date" => date} <- task,
         %{"key" => ^key, "task_id" => ^id, "outcome" => "committed_response_dropped"} <- first,
         %{"key" => ^key, "task_id" => ^id, "outcome" => "replayed"} <- retry,
         true <- String.contains?(response.output, id) do
      {:ok, state,
       [
         {"Stored task", "#{id} · #{title} · #{date}"},
         {"Create attempts",
          "2 with the same key. First response dropped. Retry returned #{id}."},
         {"Scripted agent reply", response.output}
       ]}
    else
      other -> {:error, {:unexpected_python_task_evidence, other}}
    end
  end
end
