defmodule Jido.Lab.AuditReceipts do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../audit_projection.ex"]

  alias Jido.Lab.Journeys.ReviewAndApproval.Agent

  alias Jido.{AgentServer, Signal}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Signal.Bus
  alias __MODULE__.Fixture

  @delivery "lab.audit.delivery"

  @impl true
  def definition do
    %{
      id: "audit-receipts",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.audit.rebuild")},
      summary:
        "Rebuild approved action history from a Signal log that includes repeated deliveries.",
      packages: ~w(jido),
      fixture: "Jido Signal Bus log, fresh agent on each replay, and scripted model review"
    }
  end

  @impl true
  def steps, do: [{"Rebuild the approved action history twice", &prove/1}]

  def exercise(events \\ Fixture.deliveries()) do
    messages = Enum.map(events, &Signal.new!(@delivery, &1, source: "/lab/audit-fixture"))

    with {:ok, bus} <- Bus.start_link(name: "audit-receipts-#{Jido.Id.uuid7()}") do
      try do
        with {:ok, _} <- Bus.publish(bus, messages),
             {:ok, records} <- Bus.replay(bus, @delivery),
             {:ok, first} <- rebuild(records),
             {:ok, reread} <- Bus.replay(bus, @delivery),
             {:ok, second} <- rebuild(reread) do
          {:ok,
           %{
             cursors: Enum.map(records, & &1.cursor),
             signal_ids: Enum.map(records, & &1.signal.id),
             event_ids: Enum.map(records, & &1.signal.data["event_id"]),
             first: first,
             second: second
           }}
        end
      after
        GenServer.stop(bus)
      end
    end
  end

  defp rebuild(records) do
    events = Enum.map(records, & &1.signal.data)
    signal = Agent.rebuild_signal!(%{events: events})

    Runtime.with_agent(
      Agent,
      fn agent ->
        case AgentServer.call(agent, signal) do
          {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
          {:ok, %{status: :failed, error: error}} -> {:error, error}
          {:error, _reason} = error -> error
        end
      end,
      Agent.realm_options()
    )
  end

  defp prove(state) do
    with {:ok,
          %{
            first: %{status: "complete", history: [first, second], duplicates: 2} = history,
            second: history
          } = evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check both history rebuilds and identify matching approvals, duplicates, and exclusions.",
             evidence,
             "Both rebuilds contain the same two receipts. The stale and unapproved completions are excluded."
           ) do
      {:ok, state,
       [
         {"Log deliveries", length(evidence.cursors)},
         {"Repeated events", history.duplicates},
         {"Approved receipts", Enum.join([first.receipt_id, second.receipt_id], ", ")},
         {"Approval links", Enum.join([first.approval_event, second.approval_event], ", ")},
         {"Excluded completions", Enum.join(history.excluded, ", ")},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_audit_evidence, other}}
    end
  end
end
