defmodule Jido.Lab.TelegramCaseLookup do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../../../chat/telegram/fixture.ex",
      "../../cases/case_record.ex",
      "../../telegram.ex"
    ]

  alias Jido.Lab.{Runtime, SignalStep}
  alias Jido.Lab.SupportDesk.CustomerAgent, as: Agent
  alias Jido.Lab.Journeys.Support.{CaseRecord, Telegram}

  @impl true
  def definition do
    %{
      id: "telegram-case-lookup",
      primary_agent: %{module: Jido.Lab.SupportDesk.CustomerAgent, file: "agent.ex"},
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
         deliver: &Telegram.lookup/2,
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
               status_text: "Awaiting delivery"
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
end
