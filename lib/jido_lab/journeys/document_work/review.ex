defmodule Jido.Lab.Journeys.DocumentWork.Review do
  @moduledoc "Guards a prepared document append with both an approval and the provider revision."

  alias Jido.Connect
  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.DocumentWork.Record
  alias Jido.Realm.Host

  @get "google.docs.document.get"
  @write "google.docs.document.batch_update"
  @draft "/draft.txt"

  def comment(id, message, text) do
    SQLite.in_run(id, fn ->
      case Ash.get(Record, id, not_found_error?: false) do
        {:ok, nil} ->
          with {:ok, _} <-
                 Ash.create(Record, %{id: id, message: message, comment: text <> "\n"}) do
            {:ok, %{message: message}}
          end

        {:ok, %{message: ^message}} ->
          {:ok, %{message: message}}

        {:ok, _} ->
          {:error, :review_comment_already_set}

        error ->
          error
      end
    end)
  end

  def stage(id, docs) do
    SQLite.in_run(id, fn ->
      with {:ok, record} <- Ash.get(Record, id) do
        stage_record(record, docs)
      end
    end)
  end

  defp stage_record(%{published: revision, digest: digest}, _docs) when is_binary(revision),
    do: {:ok, %{revision: revision, digest: digest, status: :published}}

  defp stage_record(record, docs) do
    with {:ok, %{document: %{text: text, revision_id: revision}}} <- read_remote(docs),
         draft = text <> record.comment,
         digest = digest(draft),
         :ok <- Host.write(docs.realm, @draft, draft),
         {:ok, _} <- Ash.update(record, %{base: revision, digest: digest}) do
      {:ok, %{revision: revision, digest: digest, status: :waiting}}
    end
  end

  def approve(id, revision, digest, docs) do
    SQLite.in_run(id, fn ->
      with {:ok, %{base: ^revision, digest: ^digest} = record} <- Ash.get(Record, id),
           {:ok, draft} <- Host.read(docs.realm, @draft),
           ^digest <- digest(draft) do
        commit(record, draft, docs)
      else
        {:error, _} = error -> error
        _ -> {:error, :document_approval_changed}
      end
    end)
  end

  defp commit(%{published: revision, digest: digest}, _draft, _docs) when is_binary(revision),
    do: {:ok, %{revision: revision, digest: digest, status: :published}}

  defp commit(record, draft, docs) do
    input = %{
      document_id: docs.id,
      write_control: %{"requiredRevisionId" => record.base},
      requests: [
        %{"insert_text" => %{"end_of_segment_location" => %{}, "text" => record.comment}}
      ]
    }

    with {:ok, plan} <- Connect.prepare(Connect.Google.Docs, @write, input, docs.options),
         {:ok, _} <-
           Connect.commit(Connect.Google.Docs, plan, input, approved(plan, docs.options)),
         {:ok, %{document: %{revision_id: revision, text: ^draft}}} <- read_remote(docs),
         {:ok, _} <- Ash.update(record, %{published: revision}) do
      {:ok, %{revision: revision, digest: record.digest, status: :published}}
    else
      {:ok, _} -> {:error, :published_document_does_not_match_draft}
      error -> error
    end
  end

  defp approved(plan, options) do
    Keyword.merge(options,
      execution_authorization: %{plan_id: plan.id},
      authorization_validator: fn approval, prepared, _ -> approval.plan_id == prepared.id end
    )
  end

  def read_remote(docs) do
    Connect.invoke(Connect.Google.Docs, @get, %{document_id: docs.id}, docs.options)
  end

  def draft_path, do: @draft
  def digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end
