defmodule Jido.Lab.Journeys.DocumentWork.Agent do
  @moduledoc "Routes Chat attachments and reviewed document changes."

  use Jido.Agent, name: "lab_document_worker", plugins: [Jido.Chat.Plugin, Jido.AI.Agent.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 1]

  alias Jido.{Chat, Joi}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.DocumentWork.{Attachment, AttachmentFixture, Review}

  state do
    schema(Joi.object(%{run: Joi.string()}))
  end

  ai do
    reasoning(ReAct)
  end

  chat do
    connection :documents do
      client(Chat.Telegram.Adapter,
        id: "lab-documents",
        credentials: %{token: "fixture"},
        transport: AttachmentFixture
      )

      rooms(["42"])
    end
  end

  routes do
    signal_source("/lab/documents")

    route "jido.chat.message.received" do
      action message, schema: Chat.Signal.MessageReceived.schema(), context: context do
        case message do
          %{"media" => [_]} ->
            Attachment.reserve(context.agent_state.run, message, context.chat)

          %{"media" => [_ | _]} ->
            {:error, :unsupported_document_media}

          %{"text" => text, "message_id" => id} ->
            Review.comment(context.agent_state.run, id, text)

          _ ->
            {:error, :unsupported_document_message}
        end
      end

      state(:unchanged)
      reply("documents.chat.accepted", from: output())
    end

    route "documents.review.stage" do
      action %{}, context: context do
        Review.stage(context.agent_state.run, context.docs, context)
      end

      state(:unchanged)
      reply("documents.review.staged", from: output())
    end

    route "documents.review.approve" do
      action %{"input" => %{"revision" => revision, "digest" => digest, "plan_id" => plan_id}},
        schema:
          Joi.object(%{
            "input" =>
              Joi.object(%{
                "revision" => Joi.string(),
                "digest" => Joi.string(),
                "plan_id" => Joi.string()
              })
          }),
        context: context do
        Review.approve(context.agent_state.run, revision, digest, plan_id, context.docs)
      end

      state(:unchanged)
      reply("documents.review.written", from: output())
    end

    route "documents.attachment.stage" do
      action %{id: id}, schema: Joi.object(%{id: Joi.string()}), context: context do
        Attachment.stage(context.agent_state.run, id, context.intake)
      end

      state(:unchanged)
      reply("documents.attachment.staged", from: output())
    end

    route "documents.attachment.complete" do
      action %{id: id}, schema: Joi.object(%{id: Joi.string()}), context: context do
        Attachment.complete(context.agent_state.run, id, context.intake.realm)
      end

      state(:unchanged)
      reply("documents.attachment.completed", from: output())
    end

    route "documents.attachment.review" do
      action %{id: id, digest: digest},
        schema: Joi.object(%{id: Joi.string(), digest: Joi.string()}),
        context: context do
        Attachment.review(context.agent_state.run, id, digest, context)
      end

      state(:unchanged)
      reply("documents.attachment.reviewed", from: output())
    end
  end
end
