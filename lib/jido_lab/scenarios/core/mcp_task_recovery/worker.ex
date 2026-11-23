defmodule Jido.Lab.McpTaskRecovery.Worker do
  use Jido.Agent, name: "lab_mcp_task_worker"

  alias Arbor.MCP.Tasks

  @input_request %{
    "format" => %{
      "method" => "elicitation/create",
      "params" => %{
        "mode" => "form",
        "message" => "Choose a format for the fixture report.",
        "requestedSchema" => %{
          "type" => "object",
          "properties" => %{"format" => %{"type" => "string", "enum" => ["brief", "detailed"]}},
          "required" => ["format"]
        }
      }
    }
  }

  routes do
    signal_source("/lab/mcp-task")

    route "lab.mcp_task.pause", as: :pause do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        context: context do
        __MODULE__.pause(id, context.task_options)
      end

      state(:unchanged)
      reply("lab.mcp_task.paused", from: output())
    end

    route "lab.mcp_task.resume", as: :resume do
      action %{id: id},
        schema: Jido.Joi.object(%{id: Jido.Joi.string()}),
        context: context do
        __MODULE__.resume(id, context.task_options)
      end

      state(:unchanged)
      reply("lab.mcp_task.resumed", from: output())
    end
  end

  def pause(id, options) do
    with {:ok, _task} <- Tasks.require_input(id, @input_request, options) do
      {:ok, %{id: id, status: :input_required}}
    end
  end

  def resume(id, options) do
    with {:ok, task} <- Tasks.get(id, options) do
      case task do
        %{"status" => "input_required"} ->
          {:ok, %{id: id, status: :input_required}}

        %{"status" => "completed", "result" => result} ->
          {:ok, %{id: id, status: :replay, result: result}}

        %{"status" => "working"} ->
          complete(id, options)

        %{"status" => status} when status in ["failed", "cancelled"] ->
          {:ok, %{id: id, status: :terminal, task_status: status}}
      end
    end
  end

  defp complete(id, options) do
    with {:ok,
          %{
            "format" => %{"result" => %{"action" => "accept", "content" => %{"format" => format}}}
          }} <-
           Tasks.take_input_responses(id, options),
         {:ok, text} <- report(format),
         result = %{"content" => [%{"type" => "text", "text" => text}]},
         {:ok, _task} <- Tasks.complete(id, result, options) do
      {:ok, %{id: id, status: :completed, result: result}}
    else
      {:ok, _input} -> fail_input(id, "The reader did not select a format.", options)
      {:error, :invalid_report_format} -> fail_input(id, "The format is unsupported.", options)
      {:error, _reason} = error -> error
    end
  end

  defp report("brief"), do: {:ok, "Brief report: 3 open items."}

  defp report("detailed"),
    do: {:ok, "Detailed report: 1 open invoice, 1 open ticket, and 1 open return."}

  defp report(_format), do: {:error, :invalid_report_format}

  defp fail_input(id, message, options) do
    error = %{"code" => -32602, "message" => message}

    with {:ok, _task} <- Tasks.fail(id, error, options) do
      {:ok, %{id: id, status: :failed}}
    end
  end
end
