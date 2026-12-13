defmodule Jido.Lab.InvoiceApproval do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../invoice_approval.ex",
      "../../invoice.ex",
      "../../invoice_review.ex",
      "../../../../chat/telegram/fixture.ex"
    ]

  alias Jido.Lab.Journeys.ReviewAndApproval.Agent

  alias Jido.AgentServer
  alias Jidoka.UI
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.InvoiceApproval.{Invoice, LinkedApproval, Review}
  alias Jidoka.UI.{Interaction, Renderer.Text}

  @impl true
  def definition do
    %{
      id: "invoice-approval",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.invoice.approve")},
      summary: "Pass the reviewed Jidoka UI revision to the Ash invoice approval action.",
      packages: ~w(jido ash_jido jido_chat jidoka_ui),
      fixture: "Ash invoice, Jidoka UI approval action, and scripted evidence review"
    }
  end

  @impl true
  def steps do
    [
      {"Reject an old approval and approve the corrected invoice", &prove/1},
      {"Review a request from a linked Telegram account", &LinkedApproval.prove/1}
    ]
  end

  def exercise do
    with {:ok, invoice} <- Ash.create(Invoice, %{total: 9_000, order_total: 12_500}) do
      try do
        Runtime.with_agent(Agent, &review(&1, invoice), Agent.realm_options())
      after
        Ash.destroy(invoice)
      end
    end
  end

  defp review(agent, invoice) do
    owner = AgentServer.snapshot(agent).agent_address

    with {:ok, initial} <- Review.surface(invoice, owner),
         stale_click = Review.click(initial),
         {:ok, ^owner, old_signal} <- Interaction.route(stale_click, initial),
         {:ok, %{status: :failed}} <- LinkedApproval.call(agent, old_signal, "operator-a"),
         {:ok, corrected} <- Ash.update(invoice, %{total: 12_500}, action: :correct),
         {:ok, current} <- Review.surface(corrected, owner),
         {:error, %UI.Error{code: :stale_region}} <- Interaction.route(stale_click, current),
         {:ok, %{status: :failed}} <- LinkedApproval.call(agent, old_signal, "operator-a"),
         {:ok, %{bill_id: nil}} <- Ash.get(Invoice, invoice.id),
         {:ok, ^owner, current_signal} <- Interaction.route(Review.click(current), current),
         {:ok, ^agent} <- Jido.resolve_agent(Runtime, owner),
         {:ok, %{status: :committed, reply: %{data: %{bill_id: bill_id, total: 12_500}}}} <-
           LinkedApproval.call(agent, current_signal, "operator-a"),
         {:ok, %{status: :failed}} <- LinkedApproval.call(agent, current_signal, "operator-a"),
         {:ok, %{bill_id: ^bill_id, bill_total: bill_total}} <- Ash.get(Invoice, invoice.id),
         {:ok, display} <- Text.render(current, catalog: Review.catalog()) do
      {:ok,
       %{display: display, bill_id: bill_id, bill_total: bill_total, stale_approval: :rejected}}
    else
      other -> {:error, {:unexpected_invoice_approval_result, other}}
    end
  end

  defp prove(state) do
    with {:ok, evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the stale approval produced no bill and the current approval produced one.",
             evidence,
             "One bill records the corrected total."
           ) do
      {:ok, state,
       [
         {"Reviewed invoice", evidence.display},
         {"Stale approval", Atom.to_string(evidence.stale_approval)},
         {"Bill total in cents", to_string(evidence.bill_total)},
         {"Scripted model review", review}
       ]}
    end
  end
end
