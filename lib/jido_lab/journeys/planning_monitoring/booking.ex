defmodule Jido.Lab.Journeys.PlanningMonitoring.Booking do
  @moduledoc "Reserves capacity in Ash before it submits an approved calendar event."

  alias Jido.{Connect, Loom}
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

  def request(run, room, id) do
    SQLite.in_run(run, fn ->
      case Ash.get(Request, id, not_found_error?: false) do
        {:ok, nil} -> open_request(room, id)
        {:ok, %{room: ^room} = request} -> {:ok, project(request)}
        {:ok, _} -> {:error, :booking_room_mismatch}
        error -> error
      end
    end)
  end

  defp open_request(room, id) do
    with {:ok, definition} <- definition(),
         {:ok, run} <- Loom.start_run(definition, %{selection: %{slot: @preferred}}),
         {:ok, _} <- Loom.open_wait(run, %{kind: :approval}),
         {:ok, request} <-
           Ash.create(Request, %{id: id, room: room, slot: @preferred, run: run.id}) do
      {:ok, project(request)}
    end
  end

  def approve(%{run: run, room: room}, %{"id" => id, "slot" => slot, "revision" => rev}) do
    SQLite.in_run(run, fn ->
      with {:ok, %{room: ^room, slot: ^slot, revision: ^rev, status: "waiting"} = request} <-
             Ash.get(Request, id),
           {:ok, loom} <- Loom.Storage.get_run(request.run),
           {:ok, _} <- signal_wait(loom, :approval_granted, %{}),
           {:ok, saved} <- Ash.update(request, %{status: "approved"}) do
        {:ok, project(saved)}
      else
        {:error, _} = error -> error
        _ -> {:error, :booking_approval_changed}
      end
    end)
  end

  def due(%{run: run, room: room}, id, calendar) do
    SQLite.in_run(run, fn ->
      with {:ok, request} <- reserve(id, room) do
        case request.status do
          "reserved" -> publish(request, calendar)
          _ -> {:ok, project(request)}
        end
      end
    end)
  end

  defp reserve(id, room) do
    Repo.transaction(fn ->
      with {:ok, %{room: ^room} = request} <- Ash.get(Request, id),
           {:ok, result} <- claim(request) do
        result
      else
        {:error, reason} -> Repo.rollback(reason)
        _ -> Repo.rollback(:booking_room_mismatch)
      end
    end)
  end

  defp claim(%{status: "approved"} = request) do
    case Ash.get(Reservation, request.slot, not_found_error?: false) do
      {:ok, nil} ->
        with {:ok, _} <- Ash.create(Reservation, %{slot: request.slot, request: request.id}) do
          Ash.update(request, %{status: "reserved"})
        end

      {:ok, _} ->
        offer_alternate(request)

      error ->
        error
    end
  end

  defp claim(request), do: {:ok, request}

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
         {:ok, %{event: %{id: event}}} <- book(request, calendar),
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
    Connect.invoke(
      Connect.Google.Calendar,
      "google.calendar.event.create",
      %{
        calendar_id: calendar.id,
        event_id: "lab" <> request.id,
        summary: "Review for conversation #{request.room}",
        start: at(request.slot, "00"),
        end: at(request.slot, "30"),
        send_updates: "none"
      },
      calendar.options
    )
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
    do: Map.take(request, [:id, :room, :slot, :run, :revision, :status, :event])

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
