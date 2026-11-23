defmodule Jido.Lab.LocalChat do
  @moduledoc "An in-process Chat adapter for lab examples."

  alias Jido.Chat.{Client, Delivery, Signal}

  def channel_type, do: :lab
  def capabilities, do: %{}
  def invoke(_, _, _), do: {:error, :unsupported}
  def normalize(_binding, %Delivery{} = delivery, _opts), do: {:ok, delivery}

  def connect(id), do: Client.new(__MODULE__, id: id)

  def message(binding, id, text) do
    room = "demo-room"

    Signal.MessageReceived.new!(
      %{
        "item_id" => id,
        "delivery_id" => id,
        "room_id" => room,
        "message_id" => id,
        "sender" => %{"id" => "lab-user"},
        "text" => text
      },
      id: id,
      source: binding.source,
      subject: Signal.Identity.conversation_subject(binding.id, room)
    )
  end
end
