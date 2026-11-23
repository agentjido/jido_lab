defmodule Jido.Lab.AshActorPolicy do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "ash-actor-policy",
      summary: "Ash denies the second actor and persists the owner's update.",
      follow_up_to: "marketplace-listing"
    }
  end
end
