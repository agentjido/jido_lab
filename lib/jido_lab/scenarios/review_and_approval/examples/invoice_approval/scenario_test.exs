defmodule Jido.Lab.InvoiceApprovalTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.InvoiceApproval

  @moduletag :lab_verification

  test "the guided review shows the corrected amount and rejects the old approval" do
    assert [
             %{
               "Reviewed invoice" => review,
               "Stale approval" => "rejected",
               "Bill total in cents" => "12500"
             },
             %{
               "Requested revision" => "1",
               "Approved revision" => "2",
               "Other account" => "Denied"
             }
           ] = run_default(InvoiceApproval)

    assert String.split(review, "\n", trim: true) == [
             "Invoice total in cents: 12500",
             "Order total in cents: 12500",
             "[Approve invoice]"
           ]
  end

  test "a changed invoice has no bill until the correct revision is approved" do
    assert {:ok, %{bill_id: id, bill_total: 12_500, stale_approval: :rejected}} =
             InvoiceApproval.exercise()

    assert {:ok, _} = Ecto.UUID.cast(id)
  end

  test "only the linked account can approve the requested Telegram revision" do
    assert {:ok, %{requested_revision: 1, approved_revision: 2, bill_id: id}} =
             InvoiceApproval.LinkedApproval.exercise()

    assert {:ok, _} = Ecto.UUID.cast(id)
  end
end
