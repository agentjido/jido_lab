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
