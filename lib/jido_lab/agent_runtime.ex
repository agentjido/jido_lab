defmodule JidoLab.AgentRuntime do
  @moduledoc "Helpers for running a short-lived agent within a lab step."

  def with_agent(module, run) do
    id = "lab-agent-#{System.unique_integer([:positive])}"

    with {:ok, agent} <- Jido.start_agent(JidoLab.Runtime, module, id: id) do
      try do
        run.(agent)
      after
        Jido.stop_agent(JidoLab.Runtime, agent)
      end
    end
  end
end
