defmodule Jido.Lab.TelegramFaqBot do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../../../chat/telegram/fixture.ex"]

  alias Jido.Chat
  alias Jido.Lab.{Runtime, SignalStep}
  alias Jido.Lab.Chat.Telegram.Fixture
  alias Jido.Lab.SupportDesk.CustomerAgent, as: Agent

  @impl true
  def definition do
    %{
      id: "telegram-faq-bot",
      primary_agent: %{module: Jido.Lab.SupportDesk.CustomerAgent, file: "agent.ex"},
      summary: "Send one Telegram FAQ reply through the Chat plugin and suppress replay.",
      packages: ~w(jido jido_chat),
      fixture: "Telegram update and reply transport fixtures"
    }
  end

  @impl true
  def steps do
    [
      {"Answer an addressed FAQ and replay its delivery",
       %SignalStep{
         via: "Telegram adapter → Chat plugin → running agent",
         source: %{file: "agent.ex", focus: ~s(route "jido.chat.message.received")},
         deliver: &deliver/2,
         exchanges: [
           %{
             label: "Addressed FAQ",
             input: %{chat_id: 123, text: "faq: hours"},
             signal: "jido.chat.message.received",
             reply: %{"chat_id" => "123", "text" => "The help desk opens at 09:00."}
           }
         ]
       }}
    ]
  end

  def exercise(input \\ %{chat_id: 123, text: "faq: hours"}) do
    Fixture.with_delivery_ids(fn addressed, unrelated ->
      Runtime.with_agent(Agent, &process_updates(&1, input, addressed, unrelated))
    end)
  end

  defp deliver(_state, input) do
    with {:ok, evidence} <- exercise(input) do
      {:ok, evidence.signal, evidence.reply}
    end
  end

  defp process_updates(server, input, addressed, unrelated) do
    %{client: client} = Enum.find(Chat.Plugin.connections(server), &(&1.name == :faq_telegram))
    question = Fixture.update(addressed, input.chat_id, input.text)
    message_id = Integer.to_string(addressed)

    with {:ok, %{signals: [signal]}} <- Chat.normalize(client, question),
         {:ok, %{status: :committed}} <- Chat.Plugin.ingest(server, :faq_telegram, signal),
         {:ok, %{"reply_parameters" => %{"message_id" => ^message_id}} = reply} <-
           collect_reply(addressed),
         :ok <- await_delivery(server, System.monotonic_time(:millisecond) + 2_000),
         {:ok, %{status: :committed}} <- Chat.Plugin.ingest(server, :faq_telegram, signal),
         {:ok, %{status: :committed}} <-
           ingest(server, client, Fixture.update(unrelated, input.chat_id, "hours?")),
         {:error, :chat_scope_denied} <-
           ingest(server, client, Fixture.update(unrelated, 999, input.text)),
         :ok <- expect_no_reply(addressed, unrelated),
         %{agent: %{state: %{answered: answered, delivered: 1}}} <-
           Jido.AgentServer.snapshot(server),
         [^message_id] <- Map.values(answered) do
      {:ok, %{signal: signal, reply: reply, answered: answered, addressed: message_id}}
    else
      other -> {:error, {:unexpected_telegram_faq_result, other}}
    end
  end

  defp ingest(server, client, raw) do
    with {:ok, %{signals: [message]}} <- Chat.normalize(client, raw) do
      Chat.Plugin.ingest(server, :faq_telegram, message)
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
end
