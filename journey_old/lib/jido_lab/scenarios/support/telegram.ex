defmodule Jido.Lab.Journeys.Support.Telegram do
  alias Jido.Chat
  alias Jido.Lab.Chat.Telegram.Fixture

  def lookup(%{server: server, record: record}, input) do
    %{client: client} = Enum.find(Chat.Plugin.connections(server), &(&1.name == :case_telegram))
    %{agent: %{state: %{delivered: delivered}}} = Jido.AgentServer.snapshot(server)

    Fixture.with_delivery_ids(fn id, _unused ->
      update =
        Fixture.update(id, input.chat_id, "case: " <> record.id,
          type: "private",
          sender: input.sender_id
        )

      with {:ok, %{signals: [signal]}} <- Chat.normalize(client, update),
           {:ok, %{status: :committed}} <- Chat.Plugin.ingest(server, :case_telegram, signal),
           {:ok, reply} <- collect_reply(id),
           :ok <-
             await_delivery(server, delivered + 1, System.monotonic_time(:millisecond) + 2_000) do
        {:ok, signal, reply}
      else
        result -> {:error, {:case_lookup_exchange_failed, result}}
      end
    end)
  end

  defp collect_reply(id) do
    receive do
      {Fixture, ^id, payload} -> {:ok, payload}
    after
      2_000 -> {:error, :case_reply_missing}
    end
  end

  defp await_delivery(server, expected, deadline) do
    %{agent: %{state: %{delivered: delivered}}} = Jido.AgentServer.snapshot(server)

    cond do
      delivered == expected ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        {:error, :delivery_result_missing}

      true ->
        Process.sleep(10)
        await_delivery(server, expected, deadline)
    end
  end
end
