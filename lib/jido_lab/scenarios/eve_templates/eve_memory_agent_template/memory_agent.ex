defmodule Jido.Lab.EveTemplates.EveMemoryAgentTemplate.MemoryAgent do
  use Jido.Agent, name: "lab_slack_preference_memory"

  alias Jido.AI.InferenceClient.Selection
  alias ReqLLM.{Context, Response}

  @answer_schema %{
    "type" => "object",
    "required" => ["preference"],
    "properties" => %{"preference" => %{"type" => ["string", "null"]}},
    "additionalProperties" => false
  }

  state do
    schema(Jido.Joi.object(%{memory: Jido.Joi.map() |> Jido.Joi.default(%{})}))
  end

  routes do
    signal_source("/lab/slack-preferences")

    route "jido.chat.message.received" do
      action input,
        schema:
          Jido.Joi.object(%{
            "text" => Jido.Joi.string(),
            "room_id" => Jido.Joi.string(),
            "conversation_kind" => Jido.Joi.string(),
            "sender" =>
              Jido.Joi.object(%{
                "id" => Jido.Joi.string(),
                "is_bot" => Jido.Joi.boolean(),
                "is_self" => Jido.Joi.boolean()
              })
          }),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        __MODULE__.receive_message(input, context)
      end

      state(from: output(:state))
      reply("lab.slack.preference.result", from: output(:reply))
    end
  end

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
