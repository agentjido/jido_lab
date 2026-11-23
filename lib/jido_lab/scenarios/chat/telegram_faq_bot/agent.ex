defmodule Jido.Lab.TelegramFaqBot.Agent do
  use Jido.Agent, name: "lab_telegram_faq_bot", plugins: [Jido.Chat.Plugin]

  alias Jido.Chat
  alias Jido.Lab.TelegramFaqBot.Fixture

  @answer "The help desk opens at 09:00."

  state do
    schema(
      Jido.Joi.object(%{
        answered: Jido.Joi.map() |> Jido.Joi.default(%{}),
        delivered: Jido.Joi.integer() |> Jido.Joi.default(0)
      })
    )
  end

  chat do
    connection :telegram do
      client(Chat.Telegram.Adapter,
        id: "lab-faq",
        credentials: %{token: "fixture"},
        transport: Fixture
      )

      rooms(["123"])
      commands([Chat.SendMessage])
    end
  end

  routes do
    route "jido.chat.message.received" do
      action message,
        schema:
          Jido.Joi.object(%{
            "text" => Jido.Joi.string() |> Jido.Joi.nullable(),
            "item_id" => Jido.Joi.string(),
            "room_id" => Jido.Joi.string(),
            "message_id" => Jido.Joi.string(),
            "sender" => Jido.Joi.object(%{"is_bot" => Jido.Joi.boolean()})
          }),
        context: context do
        __MODULE__.reply_to_faq(message, context)
      end
    end

    route("jido.chat.command.send_message", Jido.Chat.Plugin.Execute)

    route "jido.chat.command.send_message.completed" do
      action %{}, context: context do
        {:ok, Map.update!(context.agent_state, :delivered, &(&1 + 1))}
      end
    end
  end

  def reply_to_faq(
        %{"text" => "faq: hours", "item_id" => id, "sender" => sender} = message,
        context
      ) do
    state = context.agent_state

    if sender["is_bot"] || Map.has_key?(state.answered, id) do
      {:ok, state}
    else
      command =
        Jido.Chat.Signal.Policy.new!(
          Jido.Chat.Signal.SendMessage,
          %{
            "client_id" => context.chat.client_id,
            "request_id" => id <> ":reply",
            "room_id" => message["room_id"],
            "reply_to_id" => message["message_id"],
            "text" => @answer,
            "format" => "plain"
          },
          source: "urn:jido:lab:telegram-faq",
          subject: context.signal.subject
        )

      state = put_in(state.answered[id], message["message_id"])
      {:ok, state, [Jido.Agent.Directive.emit(command)]}
    end
  end

  def reply_to_faq(_message, context), do: {:ok, context.agent_state}
end
