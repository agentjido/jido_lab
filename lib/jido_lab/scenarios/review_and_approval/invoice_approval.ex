defmodule Jido.Lab.Journeys.ReviewAndApproval.InvoiceApproval do
  alias Jido.Lab.InvoiceApproval.Invoice

  @telegram_owners %{"42" => "northstar"}
  @reviewers %{"operator-a" => "northstar", "operator-b" => "alder"}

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
