defmodule Jido.Lab.Journeys.TeamCommunication.Agent do
  @moduledoc "Checks the current conversation grant before it reads evidence."

  use Jido.Agent,
    name: "lab_team_communication",
    plugins: [Jido.Chat.Plugin, Jido.Memory.Plugin]

  alias Jido.{Chat, Joi, Memory}
  alias Jido.Lab.Journeys.TeamCommunication.{Evidence, MemoryStore}

  state do
    schema(Joi.object(%{run: Joi.string(), room: Joi.string()}))
  end

  chat do
    connection :questions do
      client(Chat.Telegram.Adapter,
        id: "lab-team-questions",
        credentials: %{token: "fixture"},
        transport: Jido.Lab.Chat.Telegram.Fixture
      )

      rooms(["42", "43"])
      commands([Chat.SendMessage])
    end
  end

  memory do
    external_collection :evidence, store: {MemoryStore, %{}} do
      schema(Joi.object(%{title: Joi.string(), url: Joi.string()}))
    end
  end

  routes do
    signal_source("/lab/conversation")

    route "conversation.evidence.index" do
      action %{}, context: context do
        Evidence.index(context)
      end

      state(:unchanged)
      reply("conversation.evidence.indexed", from: output())
    end

    route "jido.chat.message.received" do
      action %{"room_id" => room, "message_id" => message},
        schema: Joi.object(%{"room_id" => Joi.string(), "message_id" => Joi.string()}),
        context: context do
        with true <- room == context.agent_state.room,
             {:ok, records} <- Memory.recall(context, :evidence),
             {:ok, answer} <- Evidence.answer(context, records) do
          {:ok, Map.merge(answer, %{message: message, room: room})}
        else
          false -> {:error, :wrong_conversation}
          error -> error
        end
      end

      state(:unchanged)
      reply("conversation.answer.ready", from: output())
    end

    route "conversation.evidence.read" do
      action %{}, context: context do
        Evidence.read_copy(context.agent_state, context.realm)
      end

      state(:unchanged)
      reply("conversation.evidence.found", from: output())
    end
  end
end
