defmodule Jido.Lab.Journeys.CustomerCoordination.Onboarding do
  alias Jido.{Chat, Connect}
  alias Jido.Lab.CustomerOnboardingAssistant.{Fixture, Record}

  @room "C1"
  @thread "1700000000.000001"

  def stage(state, key) do
    with {:ok, record} <- Ash.get(Record, state.record),
         {:ok, source} <- order(key),
         checklist = "Onboarding for order 301\n- Provision #{source["seats"]} seats\n",
         {:ok, draft} <- write_draft(key, checklist),
         {:ok, updated} <-
           Ash.update(
             record,
             %{source_revision: source["order_revision"], draft_id: draft, checklist: checklist},
             action: :stage
           ) do
      {:ok, Map.take(updated, [:revision, :source_revision, :draft_id, :checklist])}
    end
  end

  def approve(state, %{"revision" => revision}, key) do
    with {:ok, %{revision: ^revision, approved_revision: nil} = record} <-
           Ash.get(Record, state.record),
         {:ok, %{"order_revision" => source_revision}} <- order(key),
         true <- record.source_revision == source_revision,
         {:ok, _} <-
           Jido.Exec.run(Record.Jido.Approve, %{id: record.id, expected_revision: revision}, %{},
             max_attempts: 1
           ),
         {:ok, %{approved_revision: ^revision} = approved} <- Ash.get(Record, record.id),
         {:ok, _} <- send_handoff(key, approved) do
      {:ok, %{approved: approved.approved_revision}}
    else
      {:ok, %Record{}} -> {:error, :approval_unavailable}
      false -> {:error, :stale_order}
      {:error, _} = error -> error
    end
  end

  defp order(key) do
    with {:ok, %{deal: %{properties: properties}}} <-
           Connect.invoke(
             Connect.HubSpot,
             "hubspot.deals.deal.get",
             %{deal_id: "301", properties: ["order_revision", "seats"]},
             Fixture.options(key, :crm)
           ) do
      {:ok, properties}
    end
  end

  defp write_draft(key, checklist) do
    opts = Fixture.options(key, :docs)

    with {:ok, %{document: %{document_id: id}}} <-
           Connect.invoke(
             Connect.Google.Docs,
             "google.docs.document.create",
             %{title: "Onboarding for order 301"},
             opts
           ),
         input = %{
           document_id: id,
           requests: [%{"insert_text" => %{"location" => %{"index" => 1}, "text" => checklist}}]
         },
         {:ok, plan} <-
           Connect.prepare(Connect.Google.Docs, "google.docs.document.batch_update", input, opts),
         {:ok, _} <-
           Connect.commit(
             Connect.Google.Docs,
             plan,
             input,
             Keyword.merge(opts,
               execution_authorization: %{draft_id: id, plan_id: plan.id},
               authorization_validator: fn approval, prepared, _context ->
                 approval.plan_id == prepared.id and approval.draft_id == id
               end
             )
           ) do
      {:ok, id}
    end
  end

  defp send_handoff(key, approved) do
    Chat.send_text(
      Fixture.slack(key),
      @room,
      String.trim_trailing(approved.checklist) <>
        "\nReviewed Docs draft #{approved.draft_id} (#{approved.source_revision})",
      thread_id: @thread
    )
  end
end
