defmodule Jido.Lab.ChatDelivery.Agent do
  use Jido.Agent, name: "lab_chat_delivery_receiver"

  routes do
    signal_source("/lab/chat-delivery")

    route "jido.chat.message.received" do
      action %{"text" => text}, schema: Jido.Joi.object(%{"text" => Jido.Joi.string()}) do
        {:ok, %{text: text}}
      end

      state(:unchanged)
      reply("lab.chat.delivery_received", from: output())
    end
  end
end
