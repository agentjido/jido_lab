defmodule Jido.Lab.TelegramNotesAssistant.Agent do
  use Jido.Agent, name: "lab_telegram_notes", plugins: [Jido.Realm.Plugin]

  alias Jido.{Chat, Realm}

  state do
    schema(Jido.Joi.object(%{chat_id: Jido.Joi.string()}))
  end

  realms do
    realm(:notes, profile: :files)
  end

  routes do
    signal_source("/lab/telegram-notes")

    route "jido.chat.message.received" do
      action input,
        schema:
          Jido.Joi.object(%{
            "room_id" => Jido.Joi.string(),
            "text" => Jido.Joi.string() |> Jido.Joi.nullable(),
            "message_id" => Jido.Joi.string()
          }),
        context: context do
        Jido.Lab.TelegramNotesAssistant.Agent.command(context, input)
      end

      state(:unchanged)
      reply("lab.telegram.notes.completed", from: output())
    end
  end

  def command(%{agent_state: %{chat_id: room}} = context, %{"room_id" => room} = message) do
    operation(context, message)
  end

  def command(_context, _message),
    do: {:error, Jido.Error.validation_error("Chat does not own this file Realm")}

  defp operation(context, %{"text" => "note: " <> note}) when byte_size(note) > 0 do
    with {:ok, %{path: "note.txt"}} <- Realm.file(context, :notes, :create, "note.txt", note) do
      {:ok, %{status: :saved}}
    end
  end

  defp operation(context, %{"text" => "show note", "room_id" => room, "message_id" => id}) do
    with {:ok, status, text} <- read_note(context),
         {:ok, _delivery} <- Chat.send_text(context.client, room, text, reply_to_id: id) do
      {:ok, %{status: status}}
    end
  end

  defp operation(_context, _message),
    do: {:error, Jido.Error.validation_error("Unknown note command")}

  defp read_note(context) do
    case Realm.file(context, :notes, :read, "note.txt") do
      {:ok, %{content: text}} -> {:ok, :found, text}
      {:error, :not_found} -> {:ok, :absent, "No note in this chat."}
      {:error, _} = error -> error
    end
  end
end
