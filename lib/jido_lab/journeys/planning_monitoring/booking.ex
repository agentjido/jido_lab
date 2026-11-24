defmodule Jido.Lab.Journeys.PlanningMonitoring.Booking do
  @moduledoc "Reserves capacity in Ash before it submits an approved calendar event."

  alias Jido.{Connect, Loom}
  alias Jido.Connect.Error.ProviderError
  alias Jido.HTN.{Domain, Playbook}
  alias Jido.Lab.Journeys.PlanningMonitoring.{Request, Reservation}
  alias Jido.Lab.SQLite
  alias Jido.Lab.SQLite.Repo

  @preferred 9
  @alternate 10

  defmodule ConfirmSlot do
    use Jido.Action,
      name: "confirm_calendar_slot",
      schema:
        Jido.Joi.object(%{
          approved?: Jido.Joi.boolean(),
          selection: Jido.Joi.object(%{slot: Jido.Joi.integer()})
        })

    @impl true
    def run(%{approved?: true, selection: %{slot: slot}}, _), do: {:ok, %{confirmed: slot}}
    def run(_, _), do: {:error, :approval_required}
  end

  def request(run, room, id, message_id) do
    SQLite.in_run(run, fn ->
      case Ash.get(Request, id, not_found_error?: false) do
        {:ok, nil} -> open_request(room, id, message_id)
        {:ok, %{room: ^room, message_id: ^message_id} = request} -> {:ok, project(request)}
        {:ok, _} -> {:error, :booking_room_mismatch}
        error -> error
      end
    end)
  end

  defp open_request(room, id, message_id) do
    Repo.transact(fn ->
      with {:ok, definition} <- definition(),
           {:ok, run} <- Loom.start_run(definition, %{selection: %{slot: @preferred}}),
           {:ok, _} <- Loom.open_wait(run, %{kind: :approval}),
           {:ok, request} <-
             Ash.create(Request, %{
               id: id,
               room: room,
               message_id: message_id,
               slot: @preferred,
               run: run.id
             }) do
        {:ok, project(request)}
      end
    end)
  end

  def approve(%{run: run, room: room}, %{"id" => id, "slot" => slot, "revision" => rev}) do
    SQLite.in_run(run, fn ->
      Repo.transact(fn ->
        case Ash.get(Request, id) do
          {:ok, %{room: ^room, slot: ^slot, revision: ^rev} = request} ->
            approve_request(request)

          {:ok, _} ->
            {:error, :booking_approval_changed}

          {:error, _} = error ->
            error
        end
      end)
    end)
  end

  defp approve_request(%{status: "waiting"} = request) do
    with {:ok, loom} <- Loom.Storage.get_run(request.run),
         {:ok, _} <- signal_wait(loom, :approval_granted, %{}),
         {:ok, saved} <- Ash.update(request, %{status: "approved"}) do
      {:ok, project(saved)}
    end
  end

  defp approve_request(%{status: status} = request)
       when status in ["approved", "reserved", "booked"],
       do: {:ok, project(request)}

  def due(%{run: run, room: room}, id, calendar) do
    SQLite.in_run(run, fn ->
      with {:ok, target} <- calendar_target(calendar),
           {:ok, request} <- reserve(id, room, target) do
        case request.status do
          "reserved" -> publish(request, calendar)
          _ -> {:ok, project(request)}
        end
      end
    end)
  end

  defp calendar_target(%{id: id, options: options}) when is_binary(id) do
    case Keyword.get(options, :context) do
      %{connection: %{id: connection}} -> {:ok, {id, connection}}
      _ -> {:error, :booking_calendar_connection_missing}
    end
  end

  defp reserve(id, room, target) do
    Repo.transact(fn ->
      case Ash.get(Request, id) do
        {:ok, %{room: ^room} = request} -> claim(request, target)
        {:ok, _} -> {:error, :booking_room_mismatch}
        {:error, _} = error -> error
      end
    end)
  end

  defp claim(%{status: "approved"} = request, {calendar, connection}) do
    case Ash.get(Reservation, request.slot, not_found_error?: false) do
      {:ok, nil} ->
        with {:ok, _} <- Ash.create(Reservation, %{slot: request.slot, request: request.id}) do
          Ash.update(request, %{
            status: "reserved",
            calendar: calendar,
            calendar_connection: connection
          })
        end

      {:ok, _} ->
        offer_alternate(request)

      error ->
        error
    end
  end

  defp claim(%{calendar: nil} = request, _target), do: {:ok, request}

  defp claim(
         %{calendar: calendar, calendar_connection: connection} = request,
         {calendar, connection}
       ),
       do: {:ok, request}

  defp claim(_request, _target), do: {:error, :booking_calendar_changed}

  defp offer_alternate(%{slot: @preferred} = request) do
    with {:ok, loom} <- Loom.Storage.get_run(request.run),
         {:ok, loom} <-
           Loom.open_wait(loom, %{kind: :operator_input, payload: %{state_key: :selection}}),
         {:ok, loom} <- signal_wait(loom, :operator_input, %{slot: @alternate}),
         {:ok, _} <- Loom.open_wait(loom, %{kind: :approval}) do
      Ash.update(request, %{slot: @alternate, status: "waiting", revision: request.revision + 1})
    end
  end

  defp offer_alternate(_request), do: {:error, :calendar_full}

  defp publish(request, calendar) do
    slot = request.slot

    with {:ok, loom} <- Loom.Storage.get_run(request.run),
         {:ok, confirmed} <- finish(loom),
         %{confirmed: ^slot} <- Loom.snapshot(confirmed).projected_state,
         {:ok, event} <- book(request, calendar),
         {:ok, saved} <- Ash.update(request, %{event: event, status: "booked"}) do
      {:ok, project(saved)}
    else
      {:error, _} = error -> error
      _ -> {:error, :slot_changed}
    end
  end

  defp finish(%{status: :succeeded} = loom), do: {:ok, loom}
  defp finish(loom), do: Loom.step(loom)

  defp book(request, calendar) do
    input = %{
      calendar_id: calendar.id,
      event_id: "lab" <> Base.encode16(:crypto.hash(:sha256, request.id), case: :lower),
      summary: "Review for conversation #{request.room}",
      start: at(request.slot, "00"),
      end: at(request.slot, "30"),
      send_updates: "none"
    }

    with {:ok, %{event: event}} <- find_or_create_event(input, calendar.options),
         true <- matches_event?(event, input) do
      {:ok, input.event_id}
    else
      false -> {:error, :calendar_event_mismatch}
      {:error, _} = error -> error
    end
  end

  defp matches_event?(
         %{calendar_id: calendar, event_id: event, start: starts, end: ends, status: "confirmed"},
         %{calendar_id: calendar, event_id: event, start: expected_start, end: expected_end}
       ) do
    same_instant?(starts, expected_start) and same_instant?(ends, expected_end)
  end

  defp matches_event?(_event, _input), do: false

  defp same_instant?(actual, expected) when is_binary(actual) do
    with {:ok, actual, _offset} <- DateTime.from_iso8601(actual),
         {:ok, expected, _offset} <- DateTime.from_iso8601(expected) do
      DateTime.compare(actual, expected) == :eq
    else
      {:error, _reason} -> false
    end
  end

  defp same_instant?(_actual, _expected), do: false

  defp find_or_create_event(input, options) do
    lookup = Map.take(input, [:calendar_id, :event_id])

    case Connect.invoke(Connect.Google.Calendar, "google.calendar.event.get", lookup, options) do
      {:error, %ProviderError{status: 404}} ->
        Connect.invoke(Connect.Google.Calendar, "google.calendar.event.create", input, options)

      result ->
        result
    end
  end

  defp at(hour, minute),
    do: "2027-01-12T" <> String.pad_leading(Integer.to_string(hour), 2, "0") <> ":#{minute}:00Z"

  defp signal_wait(loom, kind, payload) do
    with %{id: id} <- Enum.find(loom.wait_points, &(&1.status == :open)) do
      Loom.signal(loom, %{kind: kind, run_id: loom.id, wait_point_id: id, payload: payload})
    else
      nil -> {:error, :booking_not_waiting}
    end
  end

  defp project(request),
    do: Map.take(request, [:id, :room, :message_id, :slot, :run, :revision, :status, :event])

  defp definition do
    with {:ok, domain} <-
           "Reserve team review"
           |> Domain.new()
           |> Domain.compound("booking", methods: [%{name: "reserve", subtasks: ["confirm"]}])
           |> Domain.primitive("confirm", {ConfirmSlot, []})
           |> Domain.allow("ConfirmSlot", ConfirmSlot)
           |> Domain.root("booking")
           |> Domain.build(),
         {:ok, playbook} <-
           Playbook.new(%{
             schema_version: 1,
             id: "lab/review-capacity",
             name: "Reserve team review",
             version: "v001",
             status: "active",
             default_entrypoint: "booking",
             domain: domain,
             entrypoints: [
               %{
                 id: "booking",
                 name: "Confirm an approved slot",
                 summary: "Use the current selection after its approval.",
                 root_tasks: ["booking"]
               }
             ]
           }) do
      Loom.compile(playbook)
    end
  end
end
