defmodule Jido.Lab.AuditReceipts.Projector do
  use Jido.Agent, name: "lab_audit_receipt_projector"

  routes do
    signal_source("/lab/audit-receipts")

    route "lab.audit.rebuild", as: :rebuild do
      action %{events: events},
        schema: Jido.Joi.object(%{events: Jido.Joi.list(Jido.Joi.map())}) do
        {:ok, project(events)}
      end

      state(:unchanged)
      reply("lab.audit.history", from: output())
    end
  end

  defp project(events) do
    empty = %{seen: %{}, approvals: %{}, history: [], excluded: [], duplicates: 0}

    case Enum.reduce_while(events, empty, &record_delivery/2) do
      %{seen: _seen} = projection ->
        %{
          status: "complete",
          history: Enum.reverse(projection.history),
          excluded: Enum.reverse(projection.excluded),
          duplicates: projection.duplicates
        }

      {status, id} ->
        %{status: status, event_id: id, history: []}
    end
  end

  defp record_delivery(%{"event_id" => id} = event, projection)
       when is_binary(id) and byte_size(id) > 0 do
    case Map.fetch(projection.seen, id) do
      {:ok, ^event} ->
        {:cont, %{projection | duplicates: projection.duplicates + 1}}

      {:ok, _other} ->
        {:halt, {"conflict", id}}

      :error ->
        record_event(event, put_in(projection.seen[id], event))
    end
  end

  defp record_delivery(_event, _projection), do: {:halt, {"invalid_event", nil}}

  defp record_event(
         %{
           "type" => "approved",
           "event_id" => id,
           "action_id" => action,
           "revision" => revision,
           "reviewer" => reviewer
         } = event,
         projection
       )
       when is_binary(action) and is_binary(revision) and is_binary(reviewer) do
    {:cont, put_in(projection.approvals[id], event)}
  end

  defp record_event(
         %{
           "type" => "completed",
           "event_id" => event_id,
           "action_id" => action,
           "revision" => revision,
           "approval_id" => approval_id,
           "receipt_id" => receipt_id
         },
         projection
       )
       when is_binary(action) and is_binary(revision) and is_binary(approval_id) and
              is_binary(receipt_id) do
    case Map.fetch(projection.approvals, approval_id) do
      {:ok, %{"action_id" => ^action, "revision" => ^revision, "reviewer" => reviewer}} ->
        receipt = %{
          action_id: action,
          revision: revision,
          approver: reviewer,
          approval_event: approval_id,
          completion_event: event_id,
          receipt_id: receipt_id
        }

        {:cont, %{projection | history: [receipt | projection.history]}}

      _other ->
        {:cont, %{projection | excluded: [event_id | projection.excluded]}}
    end
  end

  defp record_event(%{"event_id" => id}, _projection), do: {:halt, {"invalid_event", id}}
end
