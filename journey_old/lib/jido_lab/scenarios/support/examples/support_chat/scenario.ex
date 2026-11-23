defmodule Jido.Lab.SupportChat do
  @moduledoc "Inspect and chat with one durable support agent per sample customer."

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../desk/output_guard.ex",
      "../../desk/reasoning.ex",
      "../../desk/scope.ex",
      "../../desk/support_desk.ex",
      "../../desk/ticket_controls.ex",
      "../../desk/tools.ex"
    ]

  alias Jido.Lab.SupportDesk
  alias Jido.Lab.SupportDesk.Runtime

  @impl true
  def definition do
    %{
      id: "support-desk",
      primary_agent: %{
        module: Jido.Lab.SupportDesk.CustomerAgent,
        file: "agent.ex",
        focus: ~s(ai do)
      },
      packages: ~w(jido jido_ai jido_chat jido_signal),
      summary:
        "Chat with a durable support agent, inspect the tools it used, and manage a local queue.",
      fixture: "Local tickets and durable agents",
      check_note: "These checks read the saved ticket for the selected customer.",
      live_view: Jido.Lab.Web.SupportDeskLive,
      fields: [
        %{
          id: "customer",
          label: "Customer to inspect",
          default: "Northstar Studio",
          choices: Enum.map(SupportDesk.customers(), &elem(&1, 1))
        }
      ]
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
