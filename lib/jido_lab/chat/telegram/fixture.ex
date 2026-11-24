defmodule Jido.Lab.Chat.Telegram.Fixture do
  def with_delivery_ids(exercise) do
    batch = System.unique_integer([:positive, :monotonic])
    name = {__MODULE__, batch}
    :yes = :global.register_name(name, self())

    try do
      exercise.(batch * 10 + 1, batch * 10 + 2)
    after
      :global.unregister_name(name)
    end
  end

  def update(id, room, text, options \\ []) do
    %{
      "update_id" => id,
      "message" => %{
        "message_id" => Keyword.get(options, :message_id, id),
        "chat" => %{"id" => room, "type" => Keyword.get(options, :type, "group")},
        "from" => %{"id" => Keyword.get(options, :sender, 42), "first_name" => "Lab sender"},
        "text" => text
      }
    }
  end

  def call(
        "fixture",
        "sendMessage",
        %{"chat_id" => room, "reply_parameters" => %{"message_id" => reply_to}} = payload,
        _options
      ) do
    id = String.to_integer(reply_to)

    case :global.whereis_name({__MODULE__, div(id, 10)}) do
      :undefined ->
        {:error, :unregistered_delivery}

      observer ->
        send(observer, {__MODULE__, id, payload})

        {:ok,
         %{
           "message_id" => 900,
           "chat" => %{"id" => String.to_integer(room)},
           "text" => payload["text"]
         }}
    end
  end
end
