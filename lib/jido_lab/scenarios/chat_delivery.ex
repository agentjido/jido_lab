defmodule JidoLab.Scenarios.ChatDelivery do
  use JidoLab.Scenario, sources: ["../local_chat.ex"]

  alias Jido.Chat.Delivery
  alias Jido.Chat.Errors.Contract
  alias JidoLab.LocalChat

  @impl true
  def definition do
    %{
      id: "chat-delivery",
      packages: ~w(jido_chat jido_signal),
      chapter: "Chat",
      group: "Delivery and dispatch",
      title: "Validate a chat delivery",
      description:
        "Inspect a message from a local adapter and test a delivery identity mismatch.",
      fields: [%{id: "text", label: "Message text", default: "Can you check the order?"}]
    }
  end

  @impl true
  def setup(%{"text" => text}) do
    with {:ok, binding} <- LocalChat.connect("lab-chat") do
      {:ok, %{binding: binding, signal: LocalChat.message(binding, "delivery-1", text)}}
    end
  end

  @impl true
  def steps do
    [
      {"Normalize the local delivery", &normalize/1},
      {"Try a different delivery ID", &reject_mismatch/1}
    ]
  end

  @impl true
  def commands, do: []

  @impl true
  def close(_state), do: :ok

  defp normalize(%{binding: binding, signal: signal} = state) do
    with {:ok, delivery} <- Delivery.new(binding, "delivery-1", [signal]),
         {:ok, %Delivery{signals: [^signal]}} <- Jido.Chat.normalize(binding, delivery) do
      {:ok, state, [{"Conversation", signal.subject}, {"Message", signal.data["text"]}]}
    else
      result -> {:error, {:unexpected_delivery, result}}
    end
  end

  defp reject_mismatch(state) do
    case Delivery.new(state.binding, "different-delivery", [state.signal]) do
      {:error, %Contract{code: :context_mismatch}} ->
        {:ok, state, [{"Result", "Chat rejected the delivery ID mismatch."}]}

      result ->
        {:error, {:expected_rejection, result}}
    end
  end
end
