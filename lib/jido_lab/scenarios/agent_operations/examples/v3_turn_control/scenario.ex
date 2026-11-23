defmodule Jido.Lab.V3TurnControl do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "v3-turn-control",
      summary: "The receipt labels show which request was cancelled, rejected, or admitted."
    }
  end
end
