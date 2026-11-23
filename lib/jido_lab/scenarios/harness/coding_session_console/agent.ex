defmodule Jido.Lab.CodingSessionConsole.Agent do
  use Jido.Agent, name: "lab_coding_session_console"

  state do
    schema(Jido.Joi.object(%{session_id: Jido.Joi.string()}))
  end

  routes do
    signal_source("/lab/coding-session")

    route "lab.coding_session.deny" do
      action %{"input" => request},
        schema:
          Jido.Joi.object(%{"input" => Jido.Joi.object(%{"request_id" => Jido.Joi.string()})}),
        context: context do
        %{"request_id" => request_id} = request
        session_id = context.agent_state.session_id

        case Jido.Harness.Session.respond_approval(session_id, request_id, :deny) do
          :ok ->
            {:ok, %{decision: :denied}}

          {:error, reason} ->
            {:error, Jido.Error.execution_error("Denial failed", reason: reason)}
        end
      end

      state(:unchanged)
      reply("lab.coding_session.denied", from: output())
    end
  end
end
