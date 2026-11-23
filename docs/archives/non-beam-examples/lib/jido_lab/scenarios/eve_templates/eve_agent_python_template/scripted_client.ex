defmodule Jido.Lab.EveTemplates.EveAgentPythonTemplate.ScriptedClient do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response, ToolCall}

  @impl true
  def generate_text(model, context, _options) do
    results =
      context
      |> Context.to_list()
      |> Enum.filter(&(&1.role == :tool))
      |> Enum.map(&get_in(&1.metadata, [:tool_output]))

    with {:ok, reason, message} <- answer(results) do
      {:ok,
       %Response{
         id: "python-task-#{length(results)}",
         model: model,
         context: context,
         finish_reason: reason,
         message: message
       }}
    end
  end

  defp answer([]) do
    tool_call("create_task", %{title: "Renew the domain", due_date: "2026-12-02"})
  end

  defp answer([%{"id" => _id, "replayed" => true}]), do: tool_call("list_tasks", %{})

  defp answer([
         %{"id" => id, "replayed" => true},
         %{"tasks" => [%{"id" => id, "title" => title, "due_date" => due}]}
       ]) do
    {:ok, :stop, Context.assistant("Created #{id}: #{title}, due #{due}.")}
  end

  defp answer(results), do: {:error, {:unexpected_task_tool_results, results}}

  defp tool_call(name, input) do
    call = ToolCall.new("python-#{name}", name, Jason.encode!(input))
    {:ok, :tool_calls, Context.assistant("", tool_calls: [call])}
  end

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_text do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
