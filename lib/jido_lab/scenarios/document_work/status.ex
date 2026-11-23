defmodule Jido.Lab.TelegramFileIntake.Status do
  alias Jido.{Chat, Realm}
  alias Jido.Lab.Journeys.DocumentWork.TelegramIntake
  alias Jido.Lab.TelegramFileIntake.Import

  def lookup(id, %{"room_id" => room, "sender" => %{"id" => sender}}, context) do
    params = %{import_id: id, account_id: context.client.id, room_id: room, sender_id: sender}

    case Jido.Exec.run(Import.Jido.LookupStatus, params, %{}, max_attempts: 1) do
      {:ok, %{result: []}} -> {:error, :case_not_available}
      {:ok, %{result: [record]}} -> reply(room, record, context)
      {:error, _} = error -> error
    end
  end

  defp reply(room, record, context) do
    with {:ok, text} <- summarize(record, context),
         {:ok, _} <-
           Chat.send_text(context.client, room, text, options: context.transport_options) do
      {:ok, %{completed: record.completed, summary: text}}
    end
  end

  defp summarize(%{completed: false}, _context), do: {:ok, "Evidence import pending."}

  defp summarize(%{completed: true, path: path, digest: digest}, context) do
    with {:ok, %{content: bytes}} <- Realm.file(context, :intake, :read, path),
         true <- TelegramIntake.digest(bytes) == digest do
      first_line = bytes |> String.trim() |> String.split("\n", parts: 2) |> hd()
      {:ok, "Evidence import complete. #{first_line} (#{path})"}
    else
      false -> {:error, :content_digest_mismatch}
      {:error, _} = error -> error
    end
  end
end
