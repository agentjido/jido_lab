defmodule Jido.Lab.Inference.Fixture do
  @moduledoc """
  Builds scripted text responses for a Jido AI inference client.

  Define `reply/1` in the client module. It receives the last message and
  returns `{:tool, name, arguments}`, `{:text, text}`, or `{:error, reason}`.
  Jido AI handles each tool call as it would for a live model.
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
    end
  end

  @doc false
  def generate_text(model, context, reply) do
    with {:ok, message, finish_reason} <- to_message(reply.(List.last(context.messages))) do
      {:ok,
       %Response{
         id: Jido.Id.uuid7(),
         model: model,
         context: Context.append(context, message),
         message: message,
         finish_reason: finish_reason,
         stream?: false
       }}
    end
  end

  defp to_message({:tool, name, arguments}) do
    tool_call = ToolCall.new(nil, name, Jason.encode!(arguments))
    {:ok, Context.assistant("", tool_calls: [tool_call]), :tool_calls}
  end

  defp to_message({:text, text}), do: {:ok, Context.assistant(text), :stop}
  defp to_message({:error, _reason} = error), do: error
end
