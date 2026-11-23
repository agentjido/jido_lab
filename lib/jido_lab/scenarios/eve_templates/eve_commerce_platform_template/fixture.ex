defmodule Jido.Lab.EveTemplates.EveCommercePlatformTemplate.Fixture do
  alias Jido.{AgentServer, Chat}
  alias Jido.Lab.TelegramFaqBot.Fixture, as: Telegram

  def with_line(run) do
    key = Jido.Id.uuid7()

    client =
      Chat.Client.new!(Chat.Telegram.Adapter,
        id: "lab-shared-shopping-line",
        credentials: %{token: key},
        transport: __MODULE__
      )

    {:ok, journal} = Agent.start_link(fn -> [] end, name: journal(key))

    try do
      run.(client, key)
    after
      Agent.stop(journal)
    end
  end

  def deliver(agent, client, payment, id, shopper, text) do
    update = Telegram.update(id, shopper, text, type: "private", sender: shopper)

    with {:ok, %{signals: [%{type: "jido.chat.message.received"} = signal]}} <-
           Chat.normalize(client, update),
         {:ok, data} <- turn(agent, signal, %{payment: payment}),
         {:ok, _} <- Chat.send_text(client, signal.data["room_id"], data.text) do
      {:ok, data}
    end
  end

  def turn(agent, signal, context) do
    case AgentServer.call(agent, signal, context: context) do
      {:ok, %{status: :committed, reply: %{data: data}}} -> {:ok, data}
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      other -> {:error, {:unexpected_shopping_turn, other}}
    end
  end

  def call(key, "sendMessage", %{"chat_id" => room, "text" => text}, _opts) do
    message = %{room: room, text: text}
    :ok = Agent.update(journal(key), &[message | &1])
    {:ok, %{"message_id" => 900, "chat" => %{"id" => String.to_integer(room)}, "text" => text}}
  end

  def replies(key), do: Agent.get(journal(key), &Enum.reverse/1)

  defp journal(key), do: {:global, {__MODULE__, key}}
end
