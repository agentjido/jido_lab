defmodule Jido.Lab.V3AfterCommit do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "v3-after-commit",
      summary: "The state update is committed and the effect reports a separate failure.",
      follow_up_to: "old-jido-failed-turn"
    }
  end
end
