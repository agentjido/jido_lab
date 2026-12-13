defmodule Jido.Lab.InvoiceApproval.LinkedApproval do
  alias Jido.{AgentServer, Chat}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.InvoiceApproval.{Invoice, Review}
  alias Jido.Lab.Journeys.ReviewAndApproval.Agent
  alias Jido.Lab.Chat.Telegram.Fixture
  alias Jidoka.UI.Interaction

  def exercise do
    Runtime.with_agent(
      Agent,
      fn agent ->
        with {:ok, id, revision} <- submit(agent) do
          try do
            approve(agent, id, revision)
          after
            with {:ok, invoice} <- Ash.get(Invoice, id), do: Ash.destroy(invoice)
          end
        end
      end,
      Agent.realm_options()
    )
  end

  def call(agent, signal, account) do
    AgentServer.call(agent, signal, context: %{ui_account: account})
  end

  defp submit(agent) do
    client = Chat.Client.new!(Chat.Telegram.Adapter, id: "invoice-approval")
    id = System.unique_integer([:positive, :monotonic])
    raw = Fixture.update(id, 42, "review invoice", type: "private")

    with {:ok, %{signals: [signal]}} <- Chat.normalize(client, raw),
         {:ok, %{status: :committed, reply: %{data: %{id: invoice_id, revision: revision}}}} <-
           AgentServer.call(agent, signal) do
      {:ok, invoice_id, revision}
    else
      unexpected -> {:error, {:unexpected_invoice_submission, unexpected}}
    end
  end

  defp approve(agent, id, revision) do
    owner = AgentServer.snapshot(agent).agent_address

    with {:ok, %{revision: ^revision} = invoice} <- Ash.get(Invoice, id),
         {:ok, surface} <- Review.surface(invoice, owner),
         {:ok, ^owner, signal} <- Interaction.route(Review.click(surface), surface),
         {:ok, %{status: :failed}} <- call(agent, signal, "operator-b"),
         {:ok, %{bill_id: nil, revision: ^revision}} <- Ash.get(Invoice, id),
         {:ok, %{status: :committed, reply: %{data: %{bill_id: bill_id}}}} <-
           call(agent, signal, "operator-a"),
         {:ok, %{status: :failed}} <- call(agent, signal, "operator-a"),
         {:ok, %{bill_id: ^bill_id, revision: approved_revision}} <- Ash.get(Invoice, id),
         true <- approved_revision == revision + 1 do
      {:ok,
       %{bill_id: bill_id, requested_revision: revision, approved_revision: approved_revision}}
    else
      unexpected -> {:error, {:unexpected_linked_approval, unexpected}}
    end
  end

  def prove(state) do
    with {:ok, evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the linked UI account approves the Telegram request once.",
             evidence,
             "The linked account recorded one approval."
           ) do
      {:ok, state,
       [
         {"Requested revision", to_string(evidence.requested_revision)},
         {"Approved revision", to_string(evidence.approved_revision)},
         {"Other account", "Denied"},
         {"Scripted model review", review}
       ]}
    end
  end
end
