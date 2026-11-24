defmodule Jido.Lab.Journeys.SupportOperations.Agent do
  @moduledoc "Routes support requests through current case authorization and revision checks."

  use Jido.Agent, name: "lab_support_desk", plugins: [Jido.Chat.Plugin]

  alias Jido.{Chat, Joi}
  alias Jido.Lab.Journeys.SupportOperations.{Escalation, Identity}

  state do
    schema(Joi.object(%{run: Joi.string(), case_id: Joi.string()}))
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
        case message do
          %{"text" => "Escalate this case"} ->
            Escalation.request(context.agent_state, context.chat.principal)

          _ ->
            {:error, :unsupported_support_request}
        end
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
