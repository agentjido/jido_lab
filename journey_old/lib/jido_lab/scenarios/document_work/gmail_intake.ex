defmodule Jido.Lab.Journeys.DocumentWork.GmailIntake do
  alias Jido.{Connect, Realm}
  alias Jido.Lab.GmailAttachmentIndex.Fixture

  @manifest "manifest.json"

  def import_page(context, entries) do
    with {:ok, %{content: encoded}} <- Realm.file(context, :mail, :read, @manifest),
         {:ok, rows} <- Jason.decode(encoded),
         {:ok, updated} <- import_entries(context, entries, rows),
         {:ok, _} <- Realm.file(context, :mail, :edit, @manifest, Jason.encode!(updated)) do
      {:ok, %{rows: updated}}
    else
      {:error, reason} ->
        {:error, Jido.Error.execution_error("Attachment import failed", reason: reason)}
    end
  end

  defp import_entries(context, entries, initial) do
    entries
    |> Enum.filter(&(&1.media == "text/plain"))
    |> Enum.reduce_while({:ok, initial}, fn entry, {:ok, rows} ->
      case import_attachment(context, entry, rows) do
        {:ok, updated} -> {:cont, {:ok, updated}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp import_attachment(context, entry, rows) do
    if existing =
         Enum.find(
           rows,
           &(&1["message_id"] == entry.message_id and &1["attachment_id"] == entry.attachment_id)
         ) do
      with {:ok, %{content: bytes}} <- Realm.file(context, :mail, :read, existing["path"]),
           true <- digest(bytes) == existing["sha256"] do
        {:ok, rows}
      else
        false -> {:error, :changed_attachment}
        {:error, _} = error -> error
      end
    else
      fetch_and_save(context, entry, rows)
    end
  end

  defp fetch_and_save(context, entry, rows) do
    input = Map.take(entry, [:message_id, :attachment_id])
    path = digest(Jason.encode!([entry.message_id, entry.attachment_id])) <> ".txt"

    with {:ok, %{attachment: %{data: encoded}}} <-
           Connect.invoke(
             Connect.Gmail,
             "google.gmail.message.attachment.get",
             input,
             Fixture.credentials()
           ),
         {:ok, content} <- Base.url_decode64(encoded, padding: false),
         :ok <- save_file(context, path, content) do
      row = %{
        "message_id" => entry.message_id,
        "attachment_id" => entry.attachment_id,
        "path" => path,
        "sha256" => digest(content)
      }

      {:ok, rows ++ [row]}
    else
      :error -> {:error, :invalid_attachment_encoding}
      {:error, _} = error -> error
    end
  end

  defp save_file(context, path, content) do
    case Realm.file(context, :mail, :create, path, content) do
      {:ok, _} ->
        :ok

      {:error, :already_exists} ->
        case Realm.file(context, :mail, :read, path) do
          {:ok, %{content: ^content}} -> :ok
          {:ok, _} -> {:error, :changed_attachment}
          {:error, _} = error -> error
        end

      {:error, _} = error ->
        error
    end
  end

  defp digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end
