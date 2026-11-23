defmodule Jido.Lab.SupportDesk.TicketControls do
  use Jido.Plugin, id: "support-desk/ticket-controls"

  @signal_type "support_desk.ticket.update"
  @entry_kind :support_ticket_status

  def signal(action) when action in ["resolve", "escalate"] do
    Jido.Signal.new(@signal_type, %{action: action}, source: "/support-desk/controls")
  end

  def signal(_action), do: {:error, :invalid_ticket_action}

  def status(nil), do: "Open"

  def status(session) do
    Enum.find_value(Enum.reverse(session.thread.entries), "Open", fn entry ->
      if entry.kind in [@entry_kind, Atom.to_string(@entry_kind)], do: entry.payload["status"]
    end)
  end

  @impl true
  def derive_routes(_opts) do
    [
      %{
        path: @signal_type,
        handler: %{kind: :action, target: Jido.Lab.SupportDesk.TicketControls.Update},
        state: %{source: :output, path: []}
      }
    ]
  end

  def update(%{session: nil}, _action), do: {:error, :ticket_not_open}

  def update(%{session: session} = state, action) do
    current = status(session)
    next = next_status(current, action)

    if next == current do
      {:ok, state}
    else
      session = Jido.AI.Thread.Projection.observe(session, @entry_kind, %{status: next}, %{})
      {:ok, %{state | session: session}}
    end
  end

  defp next_status(_status, "resolve"), do: "Resolved"
  defp next_status("Open", "escalate"), do: "Waiting for human"
  defp next_status(status, "escalate"), do: status
end

defmodule Jido.Lab.SupportDesk.TicketControls.Update do
  alias Jido.Joi

  use Jido.Action,
    name: "support_desk_update_ticket",
    schema: Joi.object(%{action: Joi.enum(["resolve", "escalate"])})

  @impl true
  def run(%{action: action}, %{agent_state: state}),
    do: Jido.Lab.SupportDesk.TicketControls.update(state, action)
end
