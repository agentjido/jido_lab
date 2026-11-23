defmodule Jido.Lab.ChatDelivery do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../../../local_chat.ex"]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.Chat.Delivery
  alias Jido.Chat.Errors.Contract
  alias Jido.Lab.{LocalChat, Runtime}

  @impl true
  def definition do
    %{
      id: "chat-delivery",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "jido.chat.message.received")
      },
      packages: ~w(jido jido_chat jido_signal),
      summary: "Inspect a message from a local adapter and test a delivery identity mismatch.",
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

  defp normalize(%{binding: binding, signal: signal} = state) do
    with {:ok, delivery} <- Delivery.new(binding, "delivery-1", [signal]),
         {:ok, %Delivery{signals: [^signal]}} <- Jido.Chat.normalize(binding, delivery),
         {:ok, %{text: text}} <-
           JourneyAgent.with_fixture(
             &Runtime.call(&1, signal, context: %{chat_example: :delivery})
           ) do
      {:ok, state,
       [{"Input signal", signal.type}, {"Conversation", signal.subject}, {"Message", text}]}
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
