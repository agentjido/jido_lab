defmodule JidoLab.Scenarios.ChatBridge.Adapter do
  @moduledoc "Local Chat provider. Each binding writes to its own endpoint process."

  use Jido.Chat.Adapter

  def start_link(_opts), do: Agent.start_link(fn -> [] end)

  def messages(pid), do: Agent.get(pid, &Enum.reverse/1)

  def channel_type, do: :lab_bridge
  def capabilities, do: %{send_message: :native}
  def normalize(_client, %Jido.Chat.Delivery{} = delivery, _opts), do: {:ok, delivery}

  def invoke(_client, request, opts) do
    message = %{
      "id" => request.data["request_id"],
      "room_id" => request.data["room_id"],
      "text" => request.data["text"],
      "status" => "sent"
    }

    Agent.update(Keyword.fetch!(opts, :endpoint), fn messages ->
      if Enum.any?(messages, &(&1["id"] == message["id"])) do
        messages
      else
        Enum.take([message | messages], 120)
      end
    end)

    {:ok, message}
  end
end
