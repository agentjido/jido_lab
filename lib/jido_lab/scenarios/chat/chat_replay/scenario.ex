defmodule Jido.Lab.ChatReplay do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "chat-replay",
      summary: "One downstream turn and two receipts for the same delivery identity.",
      follow_up_to: "chat-delivery"
    }
  end
end
