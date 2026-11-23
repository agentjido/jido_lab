defmodule Jido.Lab.ChatDispatch do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "chat-dispatch",
      summary: "The recorded room, reply target, and request ID match the chosen conversation.",
      follow_up_to: "chat-delivery"
    }
  end
end
