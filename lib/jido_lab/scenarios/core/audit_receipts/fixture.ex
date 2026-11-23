defmodule Jido.Lab.AuditReceipts.Fixture do
  def deliveries do
    first = approved("event-01", "publish-17", "r2", "reviewer-12")
    done = completed("event-02", "publish-17", "r2", "event-01", "receipt-805")

    [
      first,
      done,
      first,
      done,
      approved("event-03", "export-23", "r7", "reviewer-19"),
      completed("event-04", "export-23", "r6", "event-03", "receipt-stale"),
      completed("event-05", "export-23", "r7", "event-03", "receipt-806"),
      completed("event-06", "export-31", "r1", "missing-approval", "receipt-unapproved")
    ]
  end

  defp approved(event, action, revision, reviewer) do
    %{
      "type" => "approved",
      "event_id" => event,
      "action_id" => action,
      "revision" => revision,
      "reviewer" => reviewer
    }
  end

  defp completed(event, action, revision, approval, receipt) do
    %{
      "type" => "completed",
      "event_id" => event,
      "action_id" => action,
      "revision" => revision,
      "approval_id" => approval,
      "receipt_id" => receipt
    }
  end
end
