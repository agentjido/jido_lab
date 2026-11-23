defmodule Jido.Lab.V3CausalTrace do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "v3-causal-trace",
      summary: "One trace ID spans the exchange. Each causation ID points to its parent signal.",
      follow_up_to: "lab-request-reply"
    }
  end
end
