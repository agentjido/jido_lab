defmodule Jido.Lab.TelegramCaseLookup do
  use Jido.Lab.Scenario, sources: ["../telegram_faq_bot/fixture.ex"]

  alias Jido.Chat
  alias Jido.Lab.{Runtime, SignalStep}
  alias Jido.Lab.TelegramCaseLookup.{Agent, CaseRecord}
  alias Jido.Lab.TelegramFaqBot.Fixture

  @impl true
  def definition do
    %{
      id: "telegram-case-lookup",
      primary_agent: %{module: Agent, file: "agent.ex"},
      summary: "Pass the verified Telegram sender to an Ash read policy.",
      packages: ~w(jido jido_chat ash_jido),
      fixture: "Two Telegram accounts and one Ash case",
      verification_note: "Checks who can see the case and which chat receives each reply."
    }
  end

  @impl true
  def steps do
    [
      {"Read the same case as two different senders",
       %SignalStep{
         via: "Telegram adapter → Chat plugin → running agent",
         source: %{file: "agent.ex", focus: ~s(route "jido.chat.message.received")},
         deliver: &deliver/2,
         exchanges: [
           %{
             label: "Owner",
             input: %{chat_id: 42, sender_id: 42},
             signal: "jido.chat.message.received",
             reply: %{"chat_id" => "42", "text" => "Printer replacement — Awaiting delivery"}
           },
           %{
             label: "Other account",
             input: %{chat_id: 84, sender_id: 84},
             signal: "jido.chat.message.received",
             reply: %{"chat_id" => "84", "text" => "No case is available for this account."}
           }
         ]
       }}
    ]
  end

  @impl true
  def setup(_inputs) do
    with {:ok, record} <-
           Ash.create(
             CaseRecord,
             %{
               owner_id: "northstar",
               subject: "Printer replacement",
               status: "Awaiting delivery"
             },
             authorize?: false
           ) do
      case Runtime.start_agent(Agent) do
        {:ok, server} ->
          {:ok, %{record: record, server: server}}

        {:error, _reason} = error ->
          Ash.destroy!(record, authorize?: false)
          error
      end
    end
  end

  @impl true
  def close(state) do
    stop = Runtime.stop_agent(state.server)
    destroy = Ash.destroy(state.record, authorize?: false)
    with :ok <- stop, do: destroy
  end

  defp deliver(%{server: server, record: record}, input) do
    [%{client: client}] = Chat.Plugin.connections(server)
    %{agent: %{state: %{delivered: delivered}}} = Jido.AgentServer.snapshot(server)

    Fixture.with_delivery_ids(fn id, _unused ->
      update =
        Fixture.update(id, input.chat_id, "case: " <> record.id,
          type: "private",
          sender: input.sender_id
        )

      with {:ok, %{signals: [signal]}} <- Chat.normalize(client, update),
           {:ok, %{status: :committed}} <- Chat.Plugin.ingest(server, :telegram, signal),
           {:ok, reply} <- collect_reply(id),
           :ok <-
             await_delivery(server, delivered + 1, System.monotonic_time(:millisecond) + 2_000) do
        {:ok, signal, reply}
      else
        result -> {:error, {:case_lookup_exchange_failed, result}}
      end
    end)
  end

  defp collect_reply(id) do
    receive do
      {Fixture, ^id, payload} -> {:ok, payload}
    after
      2_000 -> {:error, :case_reply_missing}
    end
  end

  defp await_delivery(server, expected, deadline) do
    %{agent: %{state: %{delivered: delivered}}} = Jido.AgentServer.snapshot(server)

    cond do
      delivered == expected ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        {:error, :delivery_result_missing}

      true ->
        Process.sleep(10)
        await_delivery(server, expected, deadline)
    end
  end
end
