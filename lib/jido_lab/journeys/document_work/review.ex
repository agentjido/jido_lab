defmodule Jido.Lab.Journeys.DocumentWork.Review do
  @moduledoc "Guards a prepared document append with both an approval and the provider revision."

  alias Jido.Connect
  alias Jido.Connect.{Error, PreparedAction}
  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.DocumentWork.Record
  alias Jido.Realm.Host

  @get "google.docs.document.get"
  @write "google.docs.document.batch_update"
  @draft "/draft.txt"

  def comment(id, message, text) do
    comment = text <> "\n"

    SQLite.in_run(id, fn ->
      case Ash.get(Record, id, not_found_error?: false) do
        {:ok, nil} ->
          with {:ok, _} <-
                 Ash.create(Record, %{id: id, message: message, comment: comment}) do
            {:ok, %{message: message}}
          end

        {:ok, %{message: ^message, comment: ^comment}} ->
          {:ok, %{message: message}}

        {:ok, %{message: ^message}} ->
          {:error, :review_comment_payload_changed}

        {:ok, _} ->
          {:error, :review_comment_already_set}

        error ->
          error
      end
    end)
  end

  def stage(id, docs) do
    SQLite.in_run(id, fn ->
      with {:ok, record} <- Ash.get(Record, id),
           :ok <- check_document(record, docs) do
        stage_record(record, docs)
      end
    end)
  end

  defp stage_record(%{published: revision, digest: digest}, _docs) when is_binary(revision),
    do: {:ok, %{revision: revision, digest: digest, status: :published}}

  defp stage_record(record, docs) do
    with {:ok, %{document: document}} <- read_remote(docs) do
      if recovered?(record, document) do
        save_published(record, document.revision_id)
      else
        stage_draft(record, document, docs)
      end
    end
  end

  defp stage_draft(record, %{document_id: document, text: text, revision_id: revision}, docs) do
    draft = text <> record.comment
    digest = digest(draft)

    with {:ok, plan} <- prepare(record, document, revision, docs.options),
         :ok <- Host.write(docs.realm, @draft, draft),
         {:ok, _} <-
           Ash.update(record, %{
             document: document,
             base: revision,
             digest: digest,
             prepared: PreparedAction.dump(plan),
             approved_digest: nil
           }) do
      {:ok, %{revision: revision, digest: digest, plan_id: plan.id, status: :waiting}}
    end
  end

  def approve(id, revision, digest, plan_id, docs) do
    SQLite.in_run(id, fn ->
      with {:ok, %{base: ^revision, digest: ^digest, prepared: %{"id" => ^plan_id}} = record} <-
             Ash.get(Record, id),
           :ok <- check_document(record, docs),
           {:ok, draft} <- Host.read(docs.realm, @draft),
           ^digest <- digest(draft) do
        commit(record, draft, plan_id, docs)
      else
        {:error, _} = error -> error
        _ -> {:error, :document_approval_changed}
      end
    end)
  end

  defp check_document(%{document: nil}, _docs), do: :ok
  defp check_document(%{document: document}, %{id: document}), do: :ok
  defp check_document(_record, _docs), do: {:error, :review_document_changed}

  defp commit(%{published: revision, digest: digest}, _draft, _plan_id, _docs)
       when is_binary(revision),
       do: {:ok, %{revision: revision, digest: digest, status: :published}}

  defp commit(record, draft, plan_id, docs) do
    with {:ok, %{document: document}} <- read_remote(docs) do
      if recovered?(record, document) do
        save_published(record, document.revision_id)
      else
        write_approved(record, draft, plan_id, docs)
      end
    end
  end

  defp recovered?(%{approved_digest: digest, digest: digest, base: base}, %{
         text: text,
         revision_id: revision
       })
       when is_binary(digest) and is_binary(revision) and revision != base,
       do: digest(text) == digest

  defp recovered?(_record, _document), do: false

  defp prepare(record, document, revision, options) do
    Connect.prepare(Connect.Google.Docs, @write, write_input(record, document, revision), options)
  end

  defp write_input(record, document, revision) do
    # Docs inserts before the body's final newline.
    text = "\n" <> String.replace_suffix(record.comment, "\n", "")

    %{
      document_id: document,
      write_control: %{"requiredRevisionId" => revision},
      requests: [
        %{"insert_text" => %{"endOfSegmentLocation" => %{}, "text" => text}}
      ]
    }
  end

  defp write_approved(record, draft, plan_id, docs) do
    input = write_input(record, record.document, record.base)

    with {:ok, plan} <- PreparedAction.load(record.prepared),
         {:ok, pending} <- Ash.update(record, %{approved_digest: record.digest}),
         {:ok, _} <- commit_plan(record, pending, plan, input, approved(plan_id, docs.options)),
         {:ok, %{document: %{revision_id: revision, text: ^draft}}} <- read_remote(docs) do
      save_published(pending, revision)
    else
      {:ok, _} -> {:error, :published_document_does_not_match_draft}
      error -> error
    end
  end

  defp commit_plan(record, pending, plan, input, options) do
    case Connect.commit(Connect.Google.Docs, plan, input, options) do
      {:error, %Error.AuthError{reason: :prepared_action_expired}} = error
      when is_nil(record.approved_digest) ->
        with {:ok, _} <- Ash.update(pending, %{approved_digest: nil}), do: error

      result ->
        result
    end
  end

  defp save_published(record, revision) do
    with {:ok, _} <- Ash.update(record, %{published: revision}) do
      {:ok, %{revision: revision, digest: record.digest, status: :published}}
    end
  end

  defp approved(plan_id, options) do
    Keyword.merge(options,
      execution_authorization: %{plan_id: plan_id},
      authorization_validator: fn approval, prepared, _ -> approval.plan_id == prepared.id end
    )
  end

  def read_remote(%{id: id, options: options}) do
    case Connect.invoke(Connect.Google.Docs, @get, %{document_id: id}, options) do
      {:ok, %{document: %{document_id: ^id} = document}} -> review_document(document)
      {:ok, _} -> {:error, :review_document_changed}
      {:error, _} = error -> error
    end
  end

  defp review_document(%{document_id: id, revision_id: revision, body: %{"content" => content}})
       when is_binary(revision) and is_list(content) do
    text =
      for %{"paragraph" => %{"elements" => elements}} <- content,
          %{"textRun" => %{"content" => text}} <- elements,
          is_binary(text),
          into: "",
          do: text

    {:ok, %{document: %{document_id: id, revision_id: revision, text: text}}}
  end

  defp review_document(_document), do: {:error, :unsupported_review_document}

  def draft_path, do: @draft
  def digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end
