defmodule JidoLab.Scenarios.ChatBridge.RoomAgent do
  @moduledoc "Jido agent that acknowledges messages in the bridge room."

  use Jido.Agent, name: "lab_bridge_room_agent"

  routes do
    signal_source("/jido-lab/bridge")

    route "lab.bridge.message", as: :message do
      action input,
        schema:
          Jido.Joi.object(%{
            origin: Jido.Joi.string(),
            text: Jido.Joi.string()
          }),
        output_schema: Jido.Joi.object(%{reply: Jido.Joi.map(), state: Jido.Joi.map()}) do
        {:ok, %{reply: %{text: "Received from #{input.origin}: #{input.text}"}, state: %{}}}
      end

      state(from: output(:state))
      reply("lab.bridge.reply", from: output(:reply))
    end
  end
end
