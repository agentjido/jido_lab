defmodule Jido.Lab.Journeys.SupportOperations.Agent do
  @moduledoc "Routes support requests through current case authorization and revision checks."

  use Jido.Agent, name: "lab_support_desk", plugins: [Jido.Chat.Plugin, Jido.AI.Agent.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 1, tools: 1]

  alias Jido.{Chat, Joi}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.SupportOperations.{Escalation, Identity}

  state do
    schema(
      Joi.object(%{
        run: Joi.string(),
        case_id: Joi.string(),
        inference_client: Joi.atom() |> Joi.optional(),
        github_provider: Joi.atom() |> Joi.optional()
      })
    )
  end

  ai do
    reasoning(ReAct)

    tools do
      action(Escalation.ChatTool)
    end
  end

  chat do
    identity_provider(Identity)
    authorizer(Identity)

    connection :support do
      client(Chat.Telegram.Adapter, id: "support-main", credentials: %{token: "fixture"})
      rooms(["42"])
    end

    connection :other do
      client(Chat.Telegram.Adapter, id: "support-other", credentials: %{token: "fixture"})
      rooms(["43"])
    end
  end

  routes do
    signal_source("/lab/support")

    route "jido.chat.message.received" do
      action message, schema: Chat.Signal.MessageReceived.schema(), context: context do
        Escalation.from_chat(message["text"], context)
      end

      state(:unchanged)
      reply("support.case.requested", from: output())
    end

    route "support.case.evidence" do
      action %{}, context: context do
        Escalation.evidence(context.agent_state, context.actor, context.realm)
      end

      state(:unchanged)
      reply("support.case.evidence.ready", from: output())
    end

    route "support.case.approve" do
      action %{"input" => %{"revision" => revision, "digest" => digest}},
        schema:
          Joi.object(%{
            "input" => Joi.object(%{"revision" => Joi.integer(), "digest" => Joi.string()})
          }),
        context: context do
        Escalation.approve(
          context.agent_state,
          context.actor,
          revision,
          digest,
          context.services
        )
      end

      state(:unchanged)
      reply("support.case.escalated", from: output())
    end

    route "support.case.publish_requested" do
      action %{id: id}, schema: Joi.object(%{id: Joi.string()}), context: context do
        Escalation.publish_requested(context.agent_state, id, context.actor, context.github)
      end

      state(:unchanged)
      reply("support.case.escalated", from: output())
    end
  end
end
