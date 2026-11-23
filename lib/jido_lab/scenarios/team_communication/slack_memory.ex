defmodule Jido.Lab.Journeys.TeamCommunication.SlackMemory do
  alias Jido.AI.InferenceClient.Selection
  alias ReqLLM.{Context, Response}

  @answer_schema %{
    "type" => "object",
    "required" => ["preference"],
    "properties" => %{"preference" => %{"type" => ["string", "null"]}},
    "additionalProperties" => false
  }

  def receive_message(%{"text" => text} = input, %{agent_state: state} = context) do
    with {:ok, path} <- scope(context.signal.source, input),
         {:ok, state, reply} <- apply_message(state, text, path, context) do
      {:ok, %{state: state, reply: reply}}
    else
      {:error, reason} ->
        {:error, Jido.Error.execution_error("Slack preference turn failed", reason: reason)}
    end
  end

  defp scope(source, %{
         "conversation_kind" => kind,
         "room_id" => room,
         "sender" => %{"id" => sender, "is_bot" => false, "is_self" => false}
       }) do
    case kind do
      "direct" -> {:ok, [source, :person, sender]}
      kind when kind in ["channel", "thread"] -> {:ok, [source, :channel, room]}
      _ -> {:error, :unsupported_conversation}
    end
  end

  defp scope(_source, _message), do: {:error, :unknown_sender}

  defp apply_message(state, "remember: " <> preference, [source, kind, id], _context) do
    memory =
      put_in(state.memory, [Access.key(source, %{}), Access.key(kind, %{}), id], preference)

    {:ok, %{state | memory: memory}, %{saved: true}}
  end

  defp apply_message(state, question, path, context) do
    memory = get_in(state.memory, path)
    input = Jason.encode!(%{question: question, preference: memory})

    prompt =
      Context.new([
        Context.system("Return the saved preference supplied in the user message, or null."),
        Context.user(input)
      ])

    client = Selection.client!(context)

    with {:ok, response} <-
           client.generate_object(
             context.recall_model,
             prompt,
             @answer_schema,
             context.recall_opts
           ),
         {:ok, preference} <- response |> Response.object() |> decode_answer() do
      {:ok, state, %{text: reply_text(preference)}}
    end
  end

  defp decode_answer(%{"preference" => preference})
       when is_binary(preference) or is_nil(preference),
       do: {:ok, preference}

  defp decode_answer(_), do: {:error, :invalid_preference_response}

  defp reply_text(nil), do: "No saved preference for this conversation."
  defp reply_text(preference), do: "Saved preference: " <> preference
end
