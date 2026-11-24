defmodule Jido.Lab.Journeys.PlanningMonitoring.ContestedSlot do
  alias Jido.{AgentServer, Chat, Loom, Signal}
  alias Jido.Lab.{ApprovalPanel, Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.PlanningMonitoring.{Agent, CalendarFixture, Request, Reservation}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../booking.ex",
      "../../record.ex",
      "../../calendar_fixture.ex"
    ],
    definition: %{
      id: "reserve-contested-slot",
      summary:
        "Run two approved reservations for one slot and approve an alternate for the second request.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_chat ash_jido jido_connect jido_praxis jido_ui),
      fixture: "Two Telegram conversations and a fixture Calendar",
      fields: [],
      trace: true
    }

  @approve "planning.slot.approve"
  @due "planning.slot.due"

  @impl true
  def setup(_params) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-capacity-" <> id)
    state = %{id: id, root: root}

    with :ok <- File.mkdir(root),
         {:ok, _} <- Request.start(id, Path.join(root, "reservations.sqlite")),
         {:ok, _} <- CalendarFixture.start(id),
         {:ok, agent} <- start_agent(id, 42),
         {:ok, second} <- start_agent(id, 43) do
      {:ok,
       Map.merge(state, %{agent: agent, second: second, calendar: CalendarFixture.calendar(id)})}
    else
      error ->
        close(state)
        error
    end
  end

  defp start_agent(id, room),
    do:
      Runtime.start_agent(Agent,
        id: "#{id}/#{room}",
        state: %{run: id, room: Integer.to_string(room)}
      )

  @impl true
  def close(state) do
    for room <- [42, 43], do: Runtime.stop_agent("#{state.id}/#{room}")
    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    if journal = GenServer.whereis(CalendarFixture.name(state.id)), do: Elixir.Agent.stop(journal)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      {"Admit two requests for the same slot", &request_both/1},
      {"Approve both requests before reservation", &approve_both/1},
      {"Deliver the two due signals concurrently", &contend/1},
      %Step{
        label: "Reject the approval for the original slot",
        signal: {@approve, & &1.stale_approval},
        observe: fn _, _ -> {:error, :stale_slot_approval_accepted} end,
        observe_error: &rejected/2
      },
      %Step{
        label: "Approve the alternate slot",
        signal: {@approve, & &1.alternate_approval},
        observe: &approved/2
      },
      %Step{
        label: "Book the alternate slot",
        signal: {@due, &%{id: &1.loser.id}},
        call_options: &options/1,
        observe: &booked/2
      },
      {"Replay both due signals and send the receipts", &replay_and_reply/1}
    ]
  end

  defp request_both(state) do
    batch = System.unique_integer([:positive, :monotonic])

    with {:ok, %{slot: 9, revision: 1} = left} <- request(state.agent, batch * 10 + 1, 42),
         {:ok, %{slot: 9, revision: 1} = right} <- request(state.second, batch * 10 + 2, 43),
         true <- left.id != right.id and left.run != right.run,
         {:ok, %{status: :waiting}} <- snapshot(state, left.run),
         {:ok, %{status: :waiting}} <- snapshot(state, right.run) do
      {:ok, Map.merge(state, %{left: left, right: right, batch: batch}),
       [
         {"Input signal", "jido.chat.message.received"},
         {"Requested slot", 9},
         {"Waiting runs", 2}
       ]}
    end
  end

  defp request(agent, id, room) do
    update = Telegram.update(id, room, "Book the review slot")

    with {:ok, %{signals: [signal]}} <- Chat.normalize(client(agent), update) do
      Chat.Plugin.ingest(agent, :calendar, signal) |> Runtime.reply()
    end
  end

  defp approve_both(state) do
    with {:ok, left} <- approval(state.agent, state.left),
         {:ok, right} <- approval(state.second, state.right),
         {:ok, %{status: "approved"}} <- Runtime.call(state.agent, left),
         {:ok, %{status: "approved"}} <- Runtime.call(state.second, right),
         {:ok, []} <- reservations(state),
         [] <- CalendarFixture.events(state.id) do
      {:ok,
       Map.merge(state, %{original_approvals: %{state.left.id => left, state.right.id => right}}),
       [{"Input signal", @approve}, {"Approved requests", 2}, {"Provider events", 0}]}
    end
  end

  defp contend(state) do
    pairs = [{state.agent, state.left}, {state.second, state.right}]

    outcomes =
      pairs
      |> Task.async_stream(fn {agent, req} -> {agent, due(state, agent, req.id)} end,
        ordered: false
      )
      |> Enum.to_list()

    with [
           {:ok, {winner_agent, {:ok, %{status: "booked", slot: 9} = winner}}},
           {:ok, {loser_agent, {:ok, %{status: "waiting", slot: 10, revision: 2} = loser}}}
         ] <- Enum.sort_by(outcomes, &outcome_status/1),
         {:ok, [%{slot: 9, request: request_id}]} when request_id == winner.id <-
           reservations(state),
         {:ok, %{status: :waiting}} <- snapshot(state, loser.run),
         {:ok, [%{id: winner_event, start: "2027-01-12T09:00:00Z", end: "2027-01-12T09:30:00Z"}]}
         when winner_event == winner.event <-
           provider_events(state),
         {:ok, alternate} <- approval(loser_agent, loser) do
      {:ok,
       Map.merge(state, %{
         agent: loser_agent,
         winner_agent: winner_agent,
         winner: winner,
         loser: loser,
         stale_approval: state.original_approvals[loser.id],
         alternate_approval: alternate
       }),
       [
         {"Input signal", @due},
         {"Contested bookings", 1},
         {"Winning request", winner.id},
         {"Alternate slot", 10},
         {"Alternate approval revision", 2}
       ]}
    else
      result -> {:error, {:capacity_outcome_mismatch, result}}
    end
  end

  defp outcome_status({:ok, {_agent, {:ok, %{status: status}}}}), do: status
  defp outcome_status(_), do: ""

  defp rejected(state, %{details: %{reason: :booking_approval_changed}}) do
    with {:ok, %{status: "waiting", slot: 10, revision: 2}} <- saved(state, state.loser.id),
         [_] <- CalendarFixture.events(state.id) do
      {:ok, state, [{"Alternate still waiting", true}, {"Provider events", 1}]}
    end
  end

  defp approved(state, %{status: "approved", slot: 10, revision: 2}) do
    with [_] <- CalendarFixture.events(state.id) do
      {:ok, state, [{"Approved slot", 10}, {"Approval revision", 2}]}
    end
  end

  defp booked(state, %{status: "booked", slot: 10, event: event} = loser) do
    with {:ok, %{status: "booked", event: ^event, revision: 2}} <- saved(state, loser.id),
         {:ok, %{status: :succeeded, projected_state: %{confirmed: 10}}} <-
           snapshot(state, loser.run),
         {:ok, [%{slot: 9}, %{slot: 10}]} <- reservations(state) do
      {:ok, %{state | loser: loser}, [{"Alternate event", event}, {"Reservations", 2}]}
    end
  end

  defp replay_and_reply(state) do
    with {:ok, %{event: west}} <- due(state, state.winner_agent, state.winner.id),
         {:ok, %{event: east}} <- due(state, state.agent, state.loser.id),
         {:ok,
          [
            %{id: ^west, start: "2027-01-12T09:00:00Z", end: "2027-01-12T09:30:00Z"},
            %{id: ^east, start: "2027-01-12T10:00:00Z", end: "2027-01-12T10:30:00Z"}
          ]} <-
           provider_events(state),
         :ok <- deliver_receipts(state) do
      {:ok, state, [{"Input signal", @due}, {"Provider events", 2}, {"Chat receipts", 2}]}
    end
  end

  defp deliver_receipts(state) do
    registration = {Telegram, state.batch}
    :yes = :global.register_name(registration, self())

    try do
      with :ok <- reply(state.winner_agent, state.winner),
           :ok <- reply(state.agent, state.loser),
           do: :ok
    after
      :global.unregister_name(registration)
    end
  end

  defp reply(agent, request) do
    id = String.to_integer(request.id)
    room = request.room
    text = "Booked review slot #{request.slot}: #{request.event}"

    with {:ok, _} <- Chat.send_text(client(agent), room, text, reply_to_id: request.id) do
      receive do
        {Telegram, ^id, %{"chat_id" => ^room, "text" => ^text}} -> :ok
      after
        100 -> {:error, :missing_booking_receipt}
      end
    end
  end

  defp approval(agent, req) do
    %{agent_address: address} = AgentServer.snapshot(agent)

    ApprovalPanel.signal(address, %{
      id: "calendar-" <> req.id,
      label: "Approve review at #{req.slot}:00",
      event: @approve,
      revision: req.revision,
      input: %{"id" => req.id, "slot" => req.slot, "revision" => req.revision}
    })
  end

  defp due(state, agent, id) do
    Runtime.call(agent, Signal.new!(@due, %{id: id}, source: "/lab/planning"), options(state))
  end

  defp client(agent),
    do: Enum.find(Chat.Plugin.connections(agent), &(&1.name == :calendar)).client

  defp options(state), do: [context: %{calendar: state.calendar}]

  defp reservations(state) do
    SQLite.in_run(state.id, fn ->
      Reservation |> Ash.Query.sort(:slot) |> Ash.read()
    end)
  end

  defp saved(state, id), do: SQLite.in_run(state.id, fn -> Ash.get(Request, id) end)

  defp snapshot(state, run),
    do: SQLite.in_run(state.id, fn -> Loom.Storage.get_snapshot(:run, run) end)

  defp provider_events(state) do
    events =
      CalendarFixture.events(state.id)
      |> Enum.sort_by(& &1.start)
      |> Enum.map(&%{id: &1.event_id, start: &1.start, end: &1.end})

    {:ok, events}
  end
end
