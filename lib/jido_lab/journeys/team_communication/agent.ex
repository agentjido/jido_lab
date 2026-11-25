defmodule Jido.Lab.Journeys.TeamCommunication.Answer do
  @moduledoc "Uses current evidence to answer a conversation question."

  alias Jido.Chat
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.TeamCommunication.Evidence
  alias Jido.Memory.Actions.RecallGranted

  use Jido.Flow,
    id: "lab/team-communication/answer",
    name: "lab_conversation_answer",
    schema: Chat.Signal.MessageReceived.schema()

  flow do
    step "check_current_grant",
         room <- input("room_id"),
         inline: [context: context] do
      Evidence.check_room(context.agent_state, room)
    end

    step("recall_evidence",
      action: RecallGranted,
      params: %{grant: :answer_evidence, enabled: result("check_current_grant", :active)}
    )

    step "generate_answer",
         recall <- result("recall_evidence", :recall),
         inline: [context: context] do
      %{agent_state: state, signal: %{data: %{"room_id" => room, "text" => question}}} = context

      with {:ok, inputs} <- Evidence.authorized_inputs(state, room, recall) do
        # Evidence can change between questions. Start a fresh Thread for each answer.
        session = Jido.Session.new(id: "#{state.run}/#{room}/#{Jido.Id.uuid7()}")

        model_context =
          Map.merge(context, %{
            jido_ai_session: session,
            jido_ai_inference_client: state.inference_client
          })

        params = %{
          input: Jason.encode!(%{question: question, evidence: inputs}),
          instructions: "Answer using only the evidence in this request.",
          tool_policy: %{requirement: :disabled},
          limits: %{model_calls: 1, tool_rounds: 0, retries: 0}
        }

        with {:ok, %{response: %{status: :completed, output: text}}} when is_binary(text) <-
               Jido.Exec.run(ReAct, params, model_context) do
          {:ok, %{inputs: inputs, text: text}}
        else
          {:ok, %{response: %{reason_code: code}}} -> {:error, {:answer_inference_failed, code}}
          {:error, _} = error -> error
        end
      end
    end

    step "deliver_answer",
         draft <- result("generate_answer"),
         inline: [context: context] do
      %{signal: signal, chat: chat} = context
      %{"room_id" => room, "message_id" => message, "item_id" => item} = signal.data

      data =
        signal.data
        |> Map.take(["room_id", "thread_id"])
        |> Map.merge(%{
          "client_id" => chat.client_id,
          "request_id" => item <> ":answer",
          "reply_to_id" => message
        })

      with {:ok, authorized} <- Evidence.delivery_answer(context.agent_state, room, draft),
           {:ok, command} <-
             Chat.Signal.Policy.new(
               Chat.Signal.SendMessage,
               Map.put(data, "text", authorized.text)
             ) do
        {:ok, Map.merge(authorized, %{room: room, message: message}),
         [%Chat.Plugin.Deliver{signal: command}]}
      end
    end

    output(result("deliver_answer"))
  end
end

defmodule Jido.Lab.Journeys.TeamCommunication.Agent do
  @moduledoc "Checks the current conversation grant before it reads evidence."

  use Jido.Agent,
    name: "lab_team_communication",
    plugins: [Jido.Chat.Plugin, Jido.Memory.Plugin]

  alias Jido.{Chat, Joi, Memory}
  alias Jido.Lab.Journeys.TeamCommunication.{Answer, Evidence, MemoryStore}

  require Answer

  state do
    schema(Joi.object(%{run: Joi.string(), room: Joi.string(), inference_client: Joi.atom()}))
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

  memory Answer do
    collection :deliveries, max_entries: 1 do
      schema(Joi.object(%{id: Joi.string(), room: Joi.string()}))
    end

    external_collection :evidence, store: {MemoryStore, %{}} do
      schema(Joi.object(%{title: Joi.string(), url: Joi.string(), issue_number: Joi.integer()}))
    end

    read(:answer_evidence, collection: :evidence, expose: [:title, :url], limit: 1)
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

    route "jido.chat.message.received", Answer do
      state(:unchanged)
      reply("conversation.answer.ready", from: output())
    end

    route "jido.chat.command.send_message.completed" do
      action %{"request_id" => request, "result" => %{"id" => id, "room_id" => room}},
        schema: Chat.SendMessage.output_schema(),
        context: context do
        receipt = Memory.remember(:deliveries, request, %{id: id, room: room})
        {:ok, context.agent_state, [receipt]}
      end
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
