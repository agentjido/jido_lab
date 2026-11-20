defmodule JidoLab.Scenarios.SupportChat do
  @moduledoc "Inspect and chat with one durable support agent per sample customer."

  use JidoLab.Scenario,
    sources: [
      "../support_desk.ex",
      "../support_desk/customer_agent.ex",
      "../support_desk/reasoning.ex",
      "../support_desk/scope.ex",
      "../support_desk/output_guard.ex",
      "../support_desk/tools.ex",
      "../support_desk/ticket_controls.ex",
      "../../jido_lab_web/live/support_desk_live.ex",
      "../../jido_lab_web/live/support_desk_live.html.heex"
    ]

  alias JidoLab.SupportDesk
  alias JidoLab.SupportDesk.Runtime

  @impl true
  def definition do
    %{
      id: "support-desk",
      packages: ~w(jido jido_ai jido_chat jido_signal),
      chapter: "Chat",
      group: "Durable agents",
      title: "Support Desk chat",
      description:
        "Chat with a durable support agent, inspect the tools it used, and manage a local queue.",
      fixture: "Local tickets and durable agents",
      check_note: "These checks read the saved ticket for the selected customer.",
      live_view: JidoLabWeb.SupportDeskLive,
      fields: [
        %{
          id: "customer",
          label: "Customer to inspect",
          default: "Northstar Studio",
          choices: Enum.map(SupportDesk.customers(), &elem(&1, 1))
        }
      ],
      guide: """
      1. Select a customer and describe a printer problem. The desk checks the request and the reply before it saves the exchange.
      2. Wait eight seconds for the agent to go offline. Send a follow-up and compare the process ID, agent ID, and saved revision.
      3. Ask for a person. Check the tool used, then select **Request human support** to add the ticket to the local queue.
      4. Select **Mark resolved** to remove the ticket from the queue. Switch customers to see a separate history.
      """
    }
  end

  @impl true
  def setup(%{"customer" => name}) do
    {id, ^name} = List.keyfind(SupportDesk.customers(), name, 1)
    {:ok, %{customer: id}}
  end

  @impl true
  def steps do
    [
      {"Read the saved ticket", &read_ticket/1},
      {"Check agent residency", &check_runtime/1},
      {"Inspect the local queue", &check_queue/1}
    ]
  end

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp read_ticket(%{customer: id} = state) do
    with {:ok, ticket} <- SupportDesk.ticket(Runtime, id) do
      {:ok, state,
       [
         {"Ticket status", ticket.status},
         {"Saved revision", to_string(ticket.revision || "None")},
         {"Saved exchanges", to_string(length(ticket.messages))}
       ]}
    end
  end

  defp check_runtime(%{customer: id} = state) do
    runtime = SupportDesk.runtime(Runtime, id)

    {:ok, state,
     [{"Agent ID", id}, {"Residency", runtime.status}, {"Process", runtime.pid || "None"}]}
  end

  defp check_queue(state) do
    with {:ok, customers} <- SupportDesk.human_queue(Runtime) do
      waiting = Enum.map_join(customers, ", ", &elem(&1, 1))
      {:ok, state, [{"Waiting for human support", if(waiting == "", do: "None", else: waiting)}]}
    end
  end
end
