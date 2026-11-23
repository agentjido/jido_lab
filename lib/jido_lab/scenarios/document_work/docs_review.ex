defmodule Jido.Lab.Journeys.DocumentWork.DocsReview do
  alias Jido.{Connect, Realm}
  alias Jido.Lab.ConnectReviewWrite.Fixture

  @draft "draft.md"
  @diff "review.diff"
  @operation "google.docs.document.batch_update"
  @change "Record the release date.\n"

  def stage(context) do
    opts = Fixture.options(context.fixture)

    with {:ok, %{document: document}} <-
           Connect.invoke(
             Connect.Google.Docs,
             "google.docs.document.get",
             %{document_id: "release"},
             opts
           ),
         {:ok, plan} <-
           Connect.prepare(
             Connect.Google.Docs,
             @operation,
             input(document.revision_id, @change),
             opts
           ),
         draft = document.text <> @change,
         {:ok, _} <- Realm.file(context, :review, :edit, @draft, draft),
         {:ok, _} <-
           Realm.file(context, :review, :edit, @diff, "#{document.revision_id}\n+ " <> @change) do
      {:ok,
       %{
         context.agent_state
         | revision: document.revision_id,
           draft: draft,
           plan: Map.from_struct(plan)
       }}
    end
  end

  def approve(
        %{plan: %{id: plan_id} = plan, revision: revision},
        %{"plan" => plan_id, "revision" => revision},
        key
      ) do
    commit(key, struct!(Connect.PreparedAction, plan), input(revision, @change))
  end

  def approve(_state, _approval, _key), do: {:error, :review_mismatch}

  def try_change(key, snapshot, change) do
    commit(key, struct!(Connect.PreparedAction, snapshot.plan), input(snapshot.revision, change))
  end

  defp input(revision, change) do
    %{
      document_id: "release",
      write_control: %{"requiredRevisionId" => revision},
      requests: [%{"insert_text" => %{"end_of_segment_location" => %{}, "text" => change}}]
    }
  end

  defp commit(key, plan, input) do
    opts =
      Keyword.merge(Fixture.options(key),
        execution_authorization: %{plan_id: plan.id},
        authorization_validator: fn approval, prepared, _context ->
          approval.plan_id == prepared.id
        end
      )

    Connect.commit(Connect.Google.Docs, plan, input, opts)
  end
end
