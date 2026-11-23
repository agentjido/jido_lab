defmodule Jido.Lab.EveTemplates.EveCommercePlatformTemplate do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../shopping.ex",
      "../../payment.ex",
      {"telegram_fixture.ex", "../../../../chat/telegram/fixture.ex"}
    ]

  alias Jido.Lab.Journeys.Commerce.Agent

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.EveTemplates.EveCommercePlatformTemplate.{Fixture, Payment}

  @impl true
  def definition do
    %{
      id: "eve-commerce-platform-template",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.commerce.refund_review")
      },
      summary: "Keep shopper records private and record one approved checkout and refund.",
      packages: ~w(jido jido_chat),
      fixture: "Two Telegram shoppers, a local payment ledger, and scripted evidence review",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-commerce-platform-template"
    }
  end

  @impl true
  def steps, do: [{"Review checkout and refund approvals on a shared line", &prove/1}]

  def exercise do
    Payment.with_ledger(fn payment ->
      Fixture.with_line(fn client, key ->
        Runtime.with_agent(Agent, fn agent ->
          deliver = &Fixture.deliver(agent, client, payment, &1, &2, &3)

          with {:ok, checkout} <- checkout(deliver, payment),
               {:ok, refund} <- refund(deliver, agent, payment, checkout.order_id) do
            {:ok,
             %{
               checkout: checkout,
               refund: refund,
               replies: Fixture.replies(key),
               ledger: Payment.snapshot(payment)
             }}
          end
        end)
      end)
    end)
  end

  defp checkout(deliver, payment) do
    with {:ok, %{status: :cart_saved}} <- deliver.(1, 42, "cart slate notebook"),
         {:ok, %{status: :watch_saved}} <- deliver.(2, 42, "watch slate notebook"),
         {:ok, %{status: :cart_saved}} <- deliver.(3, 84, "cart paper clips"),
         {:ok, %{status: :watch_saved}} <- deliver.(4, 84, "watch paper clips"),
         {:ok, %{status: :shown, text: first}} <- deliver.(5, 42, "show"),
         {:ok, %{status: :shown, text: second}} <- deliver.(6, 84, "show"),
         {:ok, %{status: :checkout_ready, checkout: approval}} <- deliver.(7, 42, "checkout"),
         command = "approve " <> approval.id,
         {:ok, %{status: :approval_denied}} <- deliver.(8, 84, command),
         %{charges: charges, attempts: []} when map_size(charges) == 0 <-
           Payment.snapshot(payment),
         {:ok, %{status: :checked_out, order_id: order_id}} <- deliver.(9, 42, command),
         {:ok, %{status: :checked_out, order_id: ^order_id}} <- deliver.(9, 42, command) do
      {:ok, %{views: [first, second], approval: approval, order_id: order_id}}
    else
      other -> {:error, {:checkout_fixture_failed, other}}
    end
  end

  defp refund(deliver, agent, payment, order_id) do
    support = %{payment: payment, reviewer_role: :support}
    shopper = %{payment: payment, reviewer_role: :shopper}
    old_review = Agent.refund_review_signal!(%{id: "refund-old-order"})

    with {:ok, %{status: :refund_period_ended}} <- deliver.(10, 42, "refund old-order"),
         {:ok, %{status: :order_unavailable}} <- deliver.(11, 84, "refund " <> order_id),
         {:ok, %{status: :request_unavailable}} <- Fixture.turn(agent, old_review, support),
         {:ok, %{status: :pending_refund, request: request}} <-
           deliver.(12, 42, "refund " <> order_id),
         review = Agent.refund_review_signal!(%{id: request.id}),
         {:ok, %{status: :review_denied}} <- Fixture.turn(agent, review, shopper),
         %{refunds: refunds, attempts: [{:charge, _}]} when map_size(refunds) == 0 <-
           Payment.snapshot(payment),
         {:ok, %{status: :refunded, refund: receipt}} <- Fixture.turn(agent, review, support),
         {:ok, %{status: :refunded, refund: ^receipt}} <- Fixture.turn(agent, review, support) do
      {:ok, %{pending: request, approved: receipt}}
    else
      other -> {:error, {:refund_fixture_failed, other}}
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, evidence} <- summarize(result),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the carts and watches stay separate. Check the approved total and count the posted charge and eligible refund after replay.",
             Map.new(evidence),
             "The correct shopper approved one charge. Support approved one refund on the eligible order."
           ) do
      {:ok, state, evidence ++ [{"Scripted model review", review}]}
    end
  end

  defp summarize(%{checkout: checkout, refund: refund, ledger: ledger}) do
    checkout_id = checkout.approval.id
    order_id = checkout.order_id
    total = checkout.approval.total

    with [%{order: %{id: ^order_id, owner: "42", total: ^total}}] <- Map.values(ledger.charges),
         [%{refund: %{order_id: ^order_id, owner: "42", total: ^total}}] <-
           Map.values(ledger.refunds),
         [{:charge, ^checkout_id}, {:refund, ^order_id}] <- ledger.attempts do
      [first, second] = checkout.views

      {:ok,
       [
         {"Shopper 42", first},
         {"Shopper 84", second},
         {"Checkout attempts", 1},
         {"Charged amount in cents", total},
         {"Approved refunds", 1},
         {"Ineligible refund attempts", 0},
         {"Refund receipt", refund.approved.id}
       ]}
    else
      other -> {:error, {:unexpected_payment_ledger, other}}
    end
  end
end
