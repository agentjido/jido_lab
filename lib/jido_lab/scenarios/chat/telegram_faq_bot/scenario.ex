defmodule Jido.Lab.TelegramFaqBot do
  use Jido.Lab.Scenario

  alias Jido.Chat
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.TelegramFaqBot.{Agent, Fixture}

  @impl true
  def definition do
    %{
      id: "telegram-faq-bot",
      primary_agent: %{module: Jido.Lab.TelegramFaqBot.Agent, file: "agent.ex"},
      summary: "Send one Telegram FAQ reply through the Chat plugin and suppress replay.",
      packages: ~w(jido jido_chat),
      fixture: "Telegram update and transport fixtures with scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Answer an addressed FAQ and replay its delivery", &prove/1}]

  def exercise do
    Fixture.with_delivery_ids(fn addressed, unrelated ->
      Runtime.with_agent(Agent, &process_updates(&1, addressed, unrelated))
    end)
  end

  defp process_updates(server, addressed, unrelated) do
    [%{client: client}] = Chat.Plugin.connections(server)
    question = Fixture.update(addressed, 123, "faq: hours")

    with {:ok, %{status: :committed}} <- ingest(server, client, question),
         {:ok, reply} <- collect_reply(addressed),
         :ok <- await_delivery(server, System.monotonic_time(:millisecond) + 2_000),
         {:ok, %{status: :committed}} <- ingest(server, client, question),
         {:ok, %{status: :committed}} <-
           ingest(server, client, Fixture.update(unrelated, 123, "hours?")),
         {:error, :chat_scope_denied} <-
           ingest(server, client, Fixture.update(unrelated, 999, "faq: hours")),
         :ok <- expect_no_reply(addressed, unrelated),
         %{agent: %{state: %{answered: answered, delivered: 1}}} <-
           Jido.AgentServer.snapshot(server) do
      {:ok, %{reply: reply, answered: answered, addressed: Integer.to_string(addressed)}}
    else
      other -> {:error, {:unexpected_telegram_faq_result, other}}
    end
  end

  defp ingest(server, client, raw) do
    with {:ok, %{signals: [message]}} <- Chat.normalize(client, raw) do
      Chat.Plugin.ingest(server, :telegram, message)
    end
  end

  defp collect_reply(addressed) do
    receive do
      {Fixture, ^addressed, reply} -> {:ok, reply}
    after
      2_000 -> {:error, :reply_missing}
    end
  end

  defp expect_no_reply(addressed, unrelated) do
    receive do
      {Fixture, id, reply} when id in [addressed, unrelated] ->
        {:error, {:extra_reply, reply}}
    after
      100 -> :ok
    end
  end

  defp await_delivery(server, deadline) do
    %{agent: %{state: %{delivered: delivered}}} = Jido.AgentServer.snapshot(server)

    cond do
      delivered == 1 ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        {:error, :delivery_result_missing}

      true ->
        Process.sleep(10)
        await_delivery(server, deadline)
    end
  end

  defp prove(state) do
    with {:ok, evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check for one reply in the questioned chat and one handled message in agent state.",
             evidence,
             "The fixture received one reply in the source chat."
           ) do
      {:ok, state,
       [
         {"Chat", evidence.reply["chat_id"]},
         {"Reply", evidence.reply["text"]},
         {"Reply to message ID", evidence.reply["reply_parameters"]["message_id"]},
         {"Handled messages", to_string(map_size(evidence.answered))},
         {"Scripted model review", review}
       ]}
    end
  end
end
