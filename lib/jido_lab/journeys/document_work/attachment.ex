defmodule Jido.Lab.Journeys.DocumentWork.Attachment do
  @moduledoc "Persists a Chat attachment reference before it writes and verifies the file."

  alias Jido.Chat
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.DocumentWork.Import
  alias Jido.Lab.SQLite
  alias Jido.Realm.Host

  def reserve(
        run,
        %{
          "room_id" => room,
          "item_id" => delivery,
          "media" => [%{"kind" => "file", "media_type" => "text/plain", "resource_ref" => ref}]
        },
        %{client_id: account}
      ) do
    id = digest(Jason.encode!([account, room, delivery]))

    SQLite.in_run(run, fn ->
      case Ash.get(Import, id, not_found_error?: false) do
        {:ok, nil} -> result(Ash.create(Import, %{id: id, ref: ref}), false)
        {:ok, %{ref: ^ref} = record} -> result({:ok, record}, true)
        {:ok, _} -> {:error, :attachment_reference_changed}
        error -> error
      end
    end)
  end

  def reserve(_run, _message, _chat), do: {:error, :expected_text_attachment}

  def stage(run, id, intake) do
    SQLite.in_run(run, fn ->
      with :ok <- check_realm(intake.realm, run),
           {:ok, record} <- Ash.get(Import, id),
           {:ok, staged} <- ensure_file(record, intake) do
        result({:ok, staged}, false)
      end
    end)
  end

  def complete(run, id, realm) do
    SQLite.in_run(run, fn ->
      with :ok <- check_realm(realm, run),
           {:ok, %{digest: checksum} = record} when is_binary(checksum) <- Ash.get(Import, id),
           {:ok, bytes} <- Host.read(realm, path(id)),
           :ok <- check_digest(bytes, checksum) do
        if record.completed do
          result({:ok, record}, true)
        else
          result(Ash.update(record, %{completed: true}), false)
        end
      else
        {:ok, _} -> {:error, :attachment_not_staged}
        error -> error
      end
    end)
  end

  def review(run, id, checksum, %{intake: %{realm: realm}} = context) do
    SQLite.in_run(run, fn ->
      with :ok <- check_realm(realm, run),
           {:ok, %{completed: true, digest: ^checksum} = record} <- Ash.get(Import, id),
           {:ok, bytes} <- Host.read(realm, path(record.id)),
           :ok <- check_digest(bytes, checksum) do
        review_verified(record, bytes, realm, context)
      else
        {:ok, %{completed: false}} -> {:error, :attachment_not_completed}
        {:ok, %Import{}} -> {:error, :attachment_digest_mismatch}
        {:error, _} = error -> error
      end
    end)
  end

  defp review_verified(%{model_request: request} = record, _bytes, _realm, _context)
       when is_binary(request),
       do: result({:ok, record}, true)

  defp review_verified(record, bytes, realm, context) do
    checksum = record.digest

    params = %{
      input: Jason.encode!(%{attachment: record.id, digest: checksum, text: bytes}),
      instructions: "Review the verified attachment text and return its supplied digest.",
      output_schema: %{
        "type" => "object",
        "properties" => %{"digest" => %{"type" => "string"}},
        "required" => ["digest"],
        "additionalProperties" => false
      },
      tool_policy: %{requirement: :disabled},
      limits: %{model_calls: 1, retries: 0}
    }

    with {:ok,
          %{
            response: %{status: :completed, output: %{"digest" => ^checksum}, request_id: request}
          }} <- Jido.Exec.run(ReAct, params, context),
         {:ok, current} <- Host.read(realm, path(record.id)),
         :ok <- check_digest(current, checksum) do
      result(Ash.update(record, %{model_request: request}), false)
    else
      {:ok, _} -> {:error, :attachment_model_review_mismatch}
      {:error, _} = error -> error
    end
  end

  defp check_realm(realm, id) do
    case Host.info(realm) do
      {:ok, %{id: ^id}} -> :ok
      {:ok, _} -> {:error, :attachment_realm_changed}
      {:error, _} = error -> error
    end
  end

  defp ensure_file(record, intake) do
    case Host.read(intake.realm, path(record.id)) do
      {:ok, bytes} ->
        with :ok <- check_digest(bytes, record.digest), do: {:ok, record}

      {:error, %{code: :not_found}} ->
        stage_download(record, intake)

      error ->
        error
    end
  end

  defp stage_download(record, intake) do
    with {:ok, bytes} <- download(record.ref, intake),
         {:ok, prepared} <- record_digest(record, bytes),
         :ok <- Host.write(intake.realm, path(record.id), bytes) do
      {:ok, prepared}
    end
  end

  defp download(ref, intake) do
    with {:ok, %{data: %{"result" => %{"content_base64" => data}}}} <-
           Chat.download_file(intake.client, ref, options: intake.options),
         {:ok, bytes} <- Base.decode64(data),
         true <- String.valid?(bytes) do
      {:ok, bytes}
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_text_attachment}
    end
  end

  defp record_digest(%{digest: nil} = record, bytes),
    do: Ash.update(record, %{digest: digest(bytes)})

  defp record_digest(record, bytes) do
    with :ok <- check_digest(bytes, record.digest), do: {:ok, record}
  end

  defp check_digest(bytes, expected) do
    if digest(bytes) == expected, do: :ok, else: {:error, :attachment_digest_mismatch}
  end

  defp result({:ok, record}, replay),
    do:
      {:ok,
       Map.merge(Map.take(record, [:id, :digest, :completed, :model_request]), %{replay: replay})}

  defp result(error, _replay), do: error

  def path(id), do: "/#{id}.txt"
  def digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end
