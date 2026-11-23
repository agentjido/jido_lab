defmodule Jido.Lab.EveTemplates.EveDiscordAgentTemplate.Agent do
  use Jido.Agent, name: "lab_discord_thread_recap", plugins: [Jido.Chat.Plugin]

  alias Jido.Chat
  alias Jido.Lab.EveTemplates.EveDiscordAgentTemplate.Transport

  state do
    schema(
      Jido.Joi.object(%{
        threads: Jido.Joi.map() |> Jido.Joi.default(%{}),
        replied: Jido.Joi.map() |> Jido.Joi.default(%{}),
        deliveries: Jido.Joi.integer() |> Jido.Joi.default(0)
      })
    )
  end

  chat do
    connection :discord do
      client(Chat.Discord.Adapter,
        id: "lab-discord-recap",
        credentials: %{token: "fixture"},
        transport: Transport,
        config: [bot_id: "700"]
      )

      rooms(["111"])
      commands([Chat.SendMessage])
    end
  end

  routes do
    route("jido.chat.message.received", Jido.Lab.EveTemplates.EveDiscordAgentTemplate.Recap)
    route("jido.chat.command.send_message", Jido.Chat.Plugin.Execute)

    route "jido.chat.command.send_message.completed" do
      action %{}, context: context do
        {:ok, Map.update!(context.agent_state, :deliveries, &(&1 + 1))}
      end
    end
  end
end

defmodule Jido.Lab.EveTemplates.EveDiscordAgentTemplate.Recap do
  use Jido.Action, name: "lab_record_or_recap_discord_thread", schema: Jido.Joi.map()

  @impl true
  def run(%{"thread_id" => thread, "sender" => %{"is_bot" => false}} = message, context)
      when is_binary(thread) do
    state = context.agent_state
    id = message["message_id"]

    cond do
      message["mentioned"] and not Map.has_key?(state.replied, id) ->
        recap(message, context, state, thread, id)

      String.starts_with?(message["text"], ["Decision: ", "Open: "]) ->
        fact = {id, message["text"]}
        threads = Map.update(state.threads, thread, [fact], &Enum.uniq(&1 ++ [fact]))
        {:ok, %{state | threads: threads}}

      true ->
        {:ok, state}
    end
  end

  def run(_message, context), do: {:ok, context.agent_state}

  defp recap(message, context, state, thread, id) do
    text =
      state.threads
      |> Map.get(thread, [])
      |> Enum.map_join("\n", fn {source_id, fact} -> "#{fact} [#{source_id}]" end)

    signal =
      Jido.Chat.Signal.Policy.new!(
        Jido.Chat.Signal.SendMessage,
        %{
          "client_id" => context.chat.client_id,
          "request_id" => id <> ":recap",
          "room_id" => message["room_id"],
          "thread_id" => thread,
          "reply_to_id" => id,
          "text" => text,
          "format" => "plain"
        },
        source: "urn:jido:lab:discord-thread-recap",
        subject: context.signal.subject
      )

    {:ok, put_in(state.replied[id], true), [Jido.Agent.Directive.emit(signal)]}
  end
end
