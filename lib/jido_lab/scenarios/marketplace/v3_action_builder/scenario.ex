defmodule Jido.Lab.V3ActionBuilder do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "v3-action-builder",
      summary:
        "Validation errors name the affected field and the artifact contains the accepted source."
    }
  end
end
