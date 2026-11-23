defmodule Jido.Lab.TelegramFileIntake.Agent do
  use Jido.Agent, name: "lab_telegram_file_intake", plugins: [Jido.Realm.Plugin]

  alias Jido.{Chat, Realm}
  alias Jido.Lab.TelegramFileIntake.Import

  realms do
    realm(:intake, profile: :files)
  end

  routes do
    signal_source("/lab/telegram-intake")

    route "jido.chat.message.received", as: :attachment do
      action input,
        schema:
          Jido.Joi.object(%{
            "room_id" => Jido.Joi.string(),
            "sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()}),
            "text" => Jido.Joi.string() |> Jido.Joi.nullable() |> Jido.Joi.optional(),
            "media" => Jido.Joi.list(Jido.Joi.map()) |> Jido.Joi.optional()
          }),
        context: context do
        case Jido.Lab.TelegramFileIntake.Agent.process_message(input, context) do
          {:ok, reply} ->
            {:ok, reply}

          {:error, reason} ->
            {:error, Jido.Error.execution_error("Telegram intake turn failed", reason: reason)}
        end
      end

      state(:unchanged)
      reply("lab.telegram.import.completed", from: output())
    end
  end

  def process_message(%{"text" => "status " <> id} = data, context),
    do: Jido.Lab.TelegramFileIntake.Status.lookup(id, data, context)

  def process_message(message, context) do
    with {:ok, record} <- process_attachment(message, context) do
      {:ok, %{id: record.id, receipt_id: record.receipt_id}}
    end
  end

  defp process_attachment(
         %{"room_id" => room, "sender" => %{"id" => sender}, "media" => [media]},
         %{client: client, delivery_id: delivery_id} = context
       ) do
    with %{
           "kind" => "file",
           "media_type" => "text/plain",
           "resource_ref" => %{"id" => file_id} = ref
         }
         when is_binary(file_id) <- media,
         id = delivery_key(client.id, room, delivery_id),
         {:ok, record} <- reserve(id, client.id, room, sender, file_id),
         {:ok, record} <- store(record, ref, context),
         {:ok, record} <- receipt(record, room, context) do
      {:ok, record}
    else
      {:error, _} = error -> error
      _ -> {:error, :expected_one_text_attachment}
    end
  end

  defp process_attachment(_message, _context), do: {:error, :expected_one_text_attachment}

  defp reserve(id, account, room, sender, file_ref) do
    case Ash.get(Import, id, not_found_error?: false) do
      {:ok, nil} ->
        params = %{
          id: id,
          account: account,
          room: room,
          sender: sender,
          file_ref: file_ref,
          path: id <> ".txt"
        }

        run(Import.Jido.Reserve, params, :import_not_authorized)

      {:ok, %{account: ^account, room: ^room, sender: ^sender, file_ref: ^file_ref} = record} ->
        {:ok, record}

      {:ok, _record} ->
        {:error, :delivery_identity_conflict}

      {:error, _} = error ->
        error
    end
  end

  defp store(%{completed: true} = record, _ref, _context), do: {:ok, record}

  defp store(record, ref, context) do
    with {:ok, record} <- prepare(record, ref, context),
         :ok <- ensure_file(record, ref, context),
         :ok <- context.after_write.() do
      run(Import.Jido.Complete, %{id: record.id}, :complete_failed)
    end
  end

  defp prepare(%{digest: nil} = record, ref, context) do
    with {:ok, bytes} <- download(ref, context),
         {:ok, prepared} <-
           run(Import.Jido.Prepare, %{id: record.id, digest: digest(bytes)}, :prepare_failed) do
      {:ok, Map.put(prepared, :downloaded_bytes, bytes)}
    end
  end

  defp prepare(record, _ref, _context), do: {:ok, record}

  defp ensure_file(record, ref, context) do
    path = record.path

    case Realm.file(context, :intake, :read, path) do
      {:ok, %{content: bytes}} ->
        check_digest(bytes, record.digest)

      {:error, :not_found} ->
        with {:ok, bytes} <- bytes_for(record, ref, context),
             :ok <- check_digest(bytes, record.digest),
             {:ok, _} <- Realm.file(context, :intake, :create, path, bytes) do
          :ok
        end

      {:error, _} = error ->
        error
    end
  end

  defp bytes_for(%{downloaded_bytes: bytes}, _ref, _context), do: {:ok, bytes}
  defp bytes_for(_record, ref, context), do: download(ref, context)

  defp download(ref, %{client: client, transport_options: options}) do
    with {:ok, %{data: %{"result" => %{"content_base64" => encoded}}}} <-
           Chat.download_file(client, ref, options: options),
         {:ok, bytes} <- Base.decode64(encoded),
         true <- String.valid?(bytes) do
      {:ok, bytes}
    else
      _ -> {:error, :invalid_text_download}
    end
  end

  defp check_digest(bytes, expected) do
    if digest(bytes) == expected, do: :ok, else: {:error, :content_digest_mismatch}
  end

  defp receipt(%{receipt_id: id} = record, _room, _context) when is_binary(id),
    do: {:ok, record}

  defp receipt(record, room, %{client: client, transport_options: options}) do
    with {:ok, %{data: %{"result" => %{"id" => id}}}} <-
           Chat.send_text(client, room, "Imported " <> record.id, options: options) do
      run(Import.Jido.SaveReceipt, %{id: record.id, receipt_id: id}, :receipt_save_failed)
    end
  end

  defp run(action, params, reason) do
    case Jido.Exec.run(action, params, %{}, max_attempts: 1) do
      {:ok, _} -> Ash.get(Import, params.id)
      {:error, _} -> {:error, reason}
    end
  end

  defp delivery_key(account, room, delivery_id),
    do: digest(Jason.encode!([account, room, delivery_id]))

  def digest(bytes), do: :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower)
end
