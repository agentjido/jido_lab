defmodule Jido.Lab.Journeys.PlanningMonitoring.Agent do
  @moduledoc "Admits Chat requests and books only the approved slot owned by each request."

  use Jido.Agent,
    name: "lab_calendar_coordinator",
    plugins: [Jido.Chat.Plugin, Jido.AI.Agent.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 1, tools: 1]

  alias Jido.{Chat, Joi}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.PlanningMonitoring.Booking

  state do
    schema(Joi.object(%{run: Joi.string(), room: Joi.string()}))
  end

  ai do
    reasoning(ReAct)

    tools do
      action(Booking.ReadAlternate)
    end
  end

  chat do
    connection :calendar do
      client(Chat.Telegram.Adapter,
        id: "lab-calendar",
        credentials: %{token: "fixture"},
        transport: Jido.Lab.Chat.Telegram.Fixture
      )

      rooms(["42", "43"])
      commands([Chat.SendMessage])
    end
  end

  routes do
    signal_source("/lab/planning")

    route "jido.chat.message.received" do
      action message, schema: Chat.Signal.MessageReceived.schema(), context: context do
        case message do
          %{
            "room_id" => room,
            "item_id" => item,
            "message_id" => message_id,
            "text" => "Book the review slot"
          } ->
            if room == context.agent_state.room do
              Booking.request(context.agent_state.run, room, item, message_id)
            else
              {:error, :booking_room_mismatch}
            end

          _ ->
            {:error, :unsupported_booking_request}
        end
      end

      state(:unchanged)
      reply("planning.slot.requested", from: output())
    end

    route "planning.slot.approve" do
      action %{"input" => input},
        schema:
          Joi.object(%{
            "input" =>
              Joi.object(%{
                "id" => Joi.string(),
                "slot" => Joi.integer(),
                "revision" => Joi.integer()
              })
          }),
        context: context do
        Booking.approve(context.agent_state, input)
      end

      state(:unchanged)
      reply("planning.slot.approved", from: output())
    end

    route "planning.slot.due" do
      action %{id: id}, schema: Joi.object(%{id: Joi.string()}), context: context do
        Booking.due(context.agent_state, id, context.calendar, context)
      end

      state(:unchanged)
      reply("planning.slot.processed", from: output())
    end
  end
end
