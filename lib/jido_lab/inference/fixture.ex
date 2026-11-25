defmodule Jido.Lab.Inference.Fixture do
  @moduledoc """
  Builds scripted text responses for a Jido AI inference client.

  Define `reply/1` in the client module. It receives the last message and
  returns `{:tool, name, arguments}`, `{:text, text}`, or `{:error, reason}`.
  Use `{:tool, id, name, arguments}` to check tool call correlation with
  a fixed ID. Jido AI handles each tool call as it would for a live model.
  Use `{:object, fields}` to return a structured model response.
  """

  alias ReqLLM.{Context, Response, ToolCall}

  defmacro __using__(_opts) do
    unsupported =
      for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
          {name, arity} != {:generate_text, 3} do
        args = Macro.generate_arguments(arity, __MODULE__)

        quote do
          @impl true
          def unquote(name)(unquote_splicing(args)), do: {:error, :not_supported}
        end
      end

    quote do
      @behaviour Jido.AI.InferenceClient

      @impl true
      def generate_text(model, context, _options) do
        Jido.Lab.Inference.Fixture.generate_text(model, context, &reply/1)
      end

      unquote_splicing(unsupported)
      defoverridable Jido.AI.InferenceClient
    end
  end

  @doc false
  def generate_text(model, context, reply) do
    result = reply.(List.last(context.messages))

    with {:ok, message, finish_reason} <- to_message(result) do
      {:ok,
       %Response{
         id: Jido.Id.uuid7(),
         model: model,
         context: Context.append(context, message),
         message: message,
         object: response_object(result),
         finish_reason: finish_reason,
         stream?: false
       }}
    end
  end

  defp to_message({:tool, name, arguments}), do: to_message({:tool, nil, name, arguments})

  defp to_message({:tool, id, name, arguments}) do
    tool_call = ToolCall.new(id, name, Jason.encode!(arguments))
    {:ok, Context.assistant("", tool_calls: [tool_call]), :tool_calls}
  end

  defp to_message({:text, text}), do: {:ok, Context.assistant(text), :stop}
  defp to_message({:object, fields}), do: to_message({:text, Jason.encode!(fields)})
  defp to_message({:error, _reason} = error), do: error

  defp response_object({:object, fields}), do: fields
  defp response_object(_result), do: nil
end
