defmodule Jido.Lab.InvoiceApproval.Agent do
  use Jido.Agent, name: "lab_invoice_approval"

  alias Jido.Lab.InvoiceApproval.Invoice

  @telegram_owners %{"42" => "northstar"}
  @reviewers %{"operator-a" => "northstar", "operator-b" => "alder"}

  routes do
    signal_source("/lab/invoice-approval")

    route "lab.invoice.approve" do
      action %{"input" => approval},
        schema:
          Jido.Joi.object(%{
            "input" =>
              Jido.Joi.object(%{
                "id" => Jido.Joi.string(),
                "revision" => Jido.Joi.integer()
              })
          }),
        context: context do
        Jido.Lab.InvoiceApproval.Agent.approve(approval, context[:ui_account])
      end

      state(:unchanged)
      reply("lab.invoice.approved", from: output())
    end

    route "jido.chat.message.received" do
      action input,
        schema:
          Jido.Joi.object(%{
            "room_id" => Jido.Joi.string(),
            "sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()}),
            "text" => Jido.Joi.string()
          }) do
        Jido.Lab.InvoiceApproval.Agent.submit(input)
      end

      state(:unchanged)
      reply("lab.invoice.submitted", from: output())
    end
  end

  def approve(%{"id" => id, "revision" => revision}, reviewer) do
    params = %{id: id, reviewed_revision: revision}

    with {:ok, owner} <- Map.fetch(@reviewers, reviewer),
         {:ok, %{result: invoice}} <-
           Jido.Exec.run(Invoice.Jido.Approve, params, %{ash: %{actor: %{id: owner}}},
             max_attempts: 1
           ) do
      {:ok, %{bill_id: invoice.bill_id, total: invoice.bill_total}}
    else
      :error ->
        {:error, Jido.Error.validation_error("Unknown UI account")}

      {:error, reason} ->
        {:error, Jido.Error.execution_error("Invoice approval rejected", reason: reason)}
    end
  end

  def submit(%{"text" => "review invoice", "room_id" => sender, "sender" => %{"id" => sender}}) do
    with {:ok, owner} <- Map.fetch(@telegram_owners, sender),
         {:ok, invoice} <-
           Ash.create(Invoice, %{owner_id: owner, total: 12_500, order_total: 12_500}) do
      {:ok, %{id: invoice.id, revision: invoice.revision}}
    else
      :error ->
        {:error, Jido.Error.validation_error("Unknown Telegram sender")}

      {:error, reason} ->
        {:error, Jido.Error.execution_error("Invoice submission failed", reason: reason)}
    end
  end

  def submit(_message),
    do: {:error, Jido.Error.validation_error("Expected an invoice request in a private chat")}
end
