defmodule Jido.Lab.EveTemplates.EveAgentPythonTemplate.CreateTask do
  use Jido.Action,
    name: "create_task",
    description: "Create one task with a title and an ISO calendar date.",
    schema: Jido.Joi.object(%{title: Jido.Joi.string(), due_date: Jido.Joi.string()}),
    output_schema: Jido.Joi.object(%{id: Jido.Joi.string(), replayed: Jido.Joi.boolean()})

  alias Jido.Lab.EveTemplates.EveAgentPythonTemplate.Service

  @impl true
  def run(%{title: title, due_date: date}, %{service: service, request_key: key}) do
    with {:ok, due} <- Date.from_iso8601(date),
         {:ok, %{"task" => %{"id" => id}, "replayed" => replayed}} <-
           Service.create(service, key, %{title: title, due_date: Date.to_iso8601(due)}) do
      {:ok, %{id: id, replayed: replayed}}
    else
      {:error, reason} ->
        {:error, Jido.Error.execution_error("Task create failed", reason: reason)}
    end
  end
end

defmodule Jido.Lab.EveTemplates.EveAgentPythonTemplate.ListTasks do
  use Jido.Action,
    name: "list_tasks",
    description: "List the records in the shared task service.",
    schema: Jido.Joi.object(%{}),
    output_schema: Jido.Joi.object(%{tasks: Jido.Joi.list(Jido.Joi.map())})

  alias Jido.Lab.EveTemplates.EveAgentPythonTemplate.Service

  @impl true
  def run(_params, %{service: service}) do
    case Service.list(service) do
      {:ok, %{"tasks" => tasks}} -> {:ok, %{tasks: tasks}}
      {:error, reason} -> {:error, Jido.Error.execution_error("Task list failed", reason: reason)}
    end
  end
end

defmodule Jido.Lab.EveTemplates.EveAgentPythonTemplate.TaskAgent do
  use Jido.AI.Agent, name: "lab_python_task_list"

  alias Jido.Lab.EveTemplates.EveAgentPythonTemplate.{CreateTask, ListTasks}

  ai do
    reasoning(Jido.AI.Reasoning.ReAct)

    tools do
      action(CreateTask)
      action(ListTasks)
    end
  end
end
