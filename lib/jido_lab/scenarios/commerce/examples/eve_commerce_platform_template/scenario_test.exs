defmodule Jido.Lab.EveTemplates.EveCommercePlatformTemplateTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EveTemplates.EveCommercePlatformTemplate

  @moduletag :lab_verification

  test "the shared line keeps the carts private and replays one approved order" do
    assert {:ok, %{checkout: checkout, ledger: ledger, replies: replies}} =
             EveCommercePlatformTemplate.exercise()

    assert [first, second] = checkout.views
    assert first == "Cart: slate notebook, 2400 cents | Watch: slate notebook, 2000 cents"
    assert second == "Cart: paper clips, 500 cents | Watch: paper clips, 400 cents"

    assert Enum.filter(replies, &String.starts_with?(&1.text, "Cart: ")) == [
             %{room: "42", text: first},
             %{room: "84", text: second}
           ]

    checkout_id = checkout.approval.id
    order_id = checkout.order_id

    assert %{^checkout_id => %{approval: approval, order: order}} = ledger.charges
    assert map_size(ledger.charges) == 1
    assert approval == %{id: checkout_id, owner: "42", product: "slate notebook", total: 2400}
    assert %{id: ^order_id, owner: "42", product: "slate notebook", total: 2400} = order

    assert Enum.filter(replies, &String.starts_with?(&1.text, "Order ")) ==
             List.duplicate(%{room: "42", text: "Order #{order_id} confirmed."}, 2)

    assert %{room: "84", text: "Checkout approval denied."} in replies
  end

  test "support approves one eligible refund and the gateway sees no ineligible attempt" do
    assert {:ok, result} = EveCommercePlatformTemplate.exercise()
    order = result.checkout.order_id
    checkout_id = result.checkout.approval.id
    refund_id = result.refund.pending.id

    assert result.refund.pending.status == :pending
    assert result.refund.approved == %{id: refund_id, order_id: order, owner: "42", total: 2400}

    assert result.ledger.refunds == %{
             order => %{
               approval: %{id: refund_id, order_id: order, owner: "42", total: 2400},
               refund: result.refund.approved
             }
           }

    assert result.ledger.attempts == [{:charge, checkout_id}, {:refund, order}]
    assert %{room: "42", text: "Refund awaits support approval."} in result.replies
    assert %{room: "42", text: "Refund request denied."} in result.replies
    assert %{room: "84", text: "Refund request denied."} in result.replies
  end
end
