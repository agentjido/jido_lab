defmodule Jido.Lab.Journeys.PlanningMonitoring.ContestedSlotTest do
  use ExUnit.Case, async: true

  alias Jido.{Chat, Signal}
  alias Jido.Lab.{Run, Runtime, SQLite}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram
  alias Jido.Lab.Journeys.PlanningMonitoring.{CalendarFixture, Request}
  alias Jido.Lab.Journeys.PlanningMonitoring.ContestedSlot, as: Scenario
  alias Jido.Lab.SQLite.Repo

  @tag :lab_verification
  test "two concurrent due signals reserve the original slot once" do
    assert {:ok, run} =
             Run.start(Map.put(Scenario.definition(), :module, Scenario), %{
               "create_reply" => "normal"
             })

    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Admit two requests for the same slot"]["Same provider message ID"]
    assert evidence["Deliver the two due signals concurrently"]["Contested bookings"] == 1

    assert evidence["Deliver the two due signals concurrently"]["Availability tool call"] ==
             "alternate-availability"

    assert evidence["Deliver the two due signals concurrently"]["Alternate start"] ==
             "2027-01-12T10:00:00Z"

    assert evidence["Reject an outdated click on the current approval surface"][
             "Outdated click refused by Jidoka UI"
           ]

    assert evidence["Reject the approval for the original slot"]["Alternate still waiting"]
    assert evidence["Replay the alternate approval"]["Approval reused"]
    assert evidence["Book the alternate slot"]["Reservations"] == 2
    assert evidence["Replay both due signals and send the receipts"]["Provider events"] == 2
    assert evidence["Replay both due signals and send the receipts"]["Chat receipts"] == 2
  end

  @tag :lab_verification
  test "a model cannot replace the confirmed Calendar window" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"create_reply" => "normal"})

    try do
      assert %{status: :running, next: 2, state: state} = run |> Run.step() |> Run.step()
      winner = Signal.new!("planning.slot.due", %{id: state.left.id}, source: "/lab/planning")
      loser = Signal.new!("planning.slot.due", %{id: state.right.id}, source: "/lab/planning")

      opts = [
        context: %{calendar: state.calendar, jido_ai_inference_client: __MODULE__.WrongWindow}
      ]

      assert {:ok, %{status: "booked", slot: 9}} = Runtime.call(state.agent, winner, opts)

      assert {:error, %{details: %{reason: :alternate_window_not_confirmed}}} =
               Runtime.call(state.second, loser, opts)

      assert {:ok, %{status: "approved", slot: 9, revision: 1}} =
               SQLite.in_run(state.id, fn -> Ash.get(Request, state.right.id) end)

      assert [_] = CalendarFixture.availability(state.id)
      assert CalendarFixture.creates(state.id) == 1
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "an accepted booking survives a lost provider reply and worker replacement" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"create_reply" => "lost"})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    assert evidence["Deliver the two due signals concurrently"]["Recovered lost reply"]
    assert evidence["Replay both due signals and send the receipts"]["Provider events"] == 2
  end

  @tag :lab_verification
  test "a reserved booking can recover only against the original calendar" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"create_reply" => "lost"})

    try do
      assert %{status: :running, next: 2, state: state} = run |> Run.step() |> Run.step()
      id = state.left.id
      due = Signal.new!("planning.slot.due", %{id: id}, source: "/lab/planning")
      original = [context: %{calendar: state.calendar}]
      other = [context: %{calendar: %{state.calendar | id: "lab-other"}}]

      assert {:error, _} = Runtime.call(state.agent, due, original)

      assert {:error, %{details: %{reason: :booking_calendar_changed}}} =
               Runtime.call(state.agent, due, other)

      assert CalendarFixture.creates(state.id) == 1
      assert {:ok, %{status: "booked"}} = Runtime.call(state.agent, due, original)
      assert [%{calendar_id: "lab-review"}] = CalendarFixture.events(state.id)
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "a cancelled event cannot satisfy a pending booking receipt" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{"create_reply" => "lost"})

    try do
      assert %{status: :running, next: 2, state: state} = run |> Run.step() |> Run.step()
      id = state.left.id
      due = Signal.new!("planning.slot.due", %{id: id}, source: "/lab/planning")
      opts = [context: %{calendar: state.calendar}]

      assert {:error, _} = Runtime.call(state.agent, due, opts)
      assert [%{event_id: event_id}] = CalendarFixture.events(state.id)
      assert :ok = CalendarFixture.cancel_event(state.id, event_id)

      assert {:error, %{details: %{reason: :calendar_event_mismatch}}} =
               Runtime.call(state.agent, due, opts)

      assert {:ok, %{status: "reserved", event: nil}} =
               SQLite.in_run(state.id, fn -> Ash.get(Request, id) end)

      assert CalendarFixture.creates(state.id) == 1
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "a failed booking insert leaves no Loom run before retry" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, %Run{state: state} = run} = Run.start(entry, %{"create_reply" => "normal"})

    try do
      client = Enum.find(Chat.Plugin.connections(state.agent), &(&1.name == :calendar)).client

      assert {:ok, %{signals: [request]}} =
               Chat.normalize(client, Telegram.update(801, 42, "Book the review slot"))

      SQLite.in_run(state.id, fn ->
        Repo.query!("""
        CREATE TRIGGER fail_request BEFORE INSERT ON booking_requests
        BEGIN SELECT RAISE(ABORT, 'fixture request insert failed'); END
        """)
      end)

      assert {:error, _} = Chat.Plugin.ingest(state.agent, :calendar, request) |> Runtime.reply()

      SQLite.in_run(state.id, fn ->
        assert %{rows: [[0]]} = Repo.query!("SELECT count(*) FROM loom_records")
        Repo.query!("DROP TRIGGER fail_request")
      end)

      assert {:ok, %{status: "waiting", run: loom_id}} =
               Chat.Plugin.ingest(state.agent, :calendar, request) |> Runtime.reply()

      assert {:ok, %{status: :waiting}} =
               SQLite.in_run(state.id, fn -> Jido.Loom.Storage.get_run(loom_id) end)
    after
      Run.stop(run)
    end
  end

  defmodule WrongWindow do
    use Jido.Lab.Inference.Fixture

    def reply(%{role: :tool}) do
      {:object, %{"start" => "2027-01-12T09:00:00Z", "end" => "2027-01-12T09:30:00Z"}}
    end

    defdelegate reply(message),
      to: Jido.Lab.Journeys.PlanningMonitoring.ContestedSlot.AvailabilityFixture
  end
end
