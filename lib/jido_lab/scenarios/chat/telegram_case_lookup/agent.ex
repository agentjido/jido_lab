defmodule Jido.Lab.TelegramCaseLookup.Agent do
  use Jido.Agent, name: "lab_telegram_case_lookup", plugins: [Jido.Chat.Plugin]

  alias Jido.Chat
  alias Jido.Lab.TelegramCaseLookup.CaseRecord
  alias Jido.Lab.TelegramFaqBot.Fixture

  @principals %{"42" => "northstar", "84" => "alder"}
  @unavailable "No case is available for this account."

  state do
    schema(Jido.Joi.object(%{delivered: Jido.Joi.integer() |> Jido.Joi.default(0)}))
  end

  chat do
    connection :telegram do
      client(Chat.Telegram.Adapter,
        id: "lab-case-lookup",
        credentials: %{token: "fixture"},
        transport: Fixture
      )

      rooms(["42", "84"])
      commands([Chat.SendMessage])
    end
  end

  routes do
    route "jido.chat.message.received" do
      action input,
        schema:
          Jido.Joi.object(%{
            "room_id" => Jido.Joi.string(),
            "item_id" => Jido.Joi.string(),
            "sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()}),
            "text" => Jido.Joi.string(),
            "message_id" => Jido.Joi.string()
          }),
        context: context do
        __MODULE__.lookup(input, context)
      end
    end

    route("jido.chat.command.send_message", Chat.Plugin.Execute)

    route "jido.chat.command.send_message.completed" do
      action %{}, context: context do
        {:ok, Map.update!(context.agent_state, :delivered, &(&1 + 1))}
      end
    end
  end

  def lookup(
        %{
          "room_id" => room,
          "item_id" => item_id,
          "sender" => %{"id" => room},
          "text" => "case: " <> case_id,
          "message_id" => message_id
        },
        context
      ) do
    with {:ok, principal} <- Map.fetch(@principals, room),
         {:ok, %{result: cases}} <-
           Jido.Exec.run(
             CaseRecord.Jido.Lookup,
             %{case_id: case_id},
             %{ash: %{actor: %{id: principal}, authorize?: true}},
             max_attempts: 1
           ) do
      command =
        Chat.Signal.Policy.new!(
          Chat.Signal.SendMessage,
          %{
            "client_id" => context.chat.client_id,
            "request_id" => item_id <> ":reply",
            "room_id" => room,
            "reply_to_id" => message_id,
            "text" => format_reply(cases),
            "format" => "plain"
          },
          source: "urn:jido:lab:telegram-case-lookup",
          subject: context.signal.subject
        )

      {:ok, context.agent_state, [Jido.Agent.Directive.emit(command)]}
    else
      :error ->
        {:error, Jido.Error.validation_error("Unknown fixture sender")}

      {:error, reason} ->
        {:error, Jido.Error.execution_error("Case lookup failed", reason: reason)}
    end
  end

  def lookup(_message, _context) do
    {:error,
     Jido.Error.validation_error("Expected a case lookup from the account's private chat")}
  end

  defp format_reply([%{subject: subject, status: status}]), do: "#{subject} — #{status}"
  defp format_reply([]), do: @unavailable
end
