defmodule Jido.Lab.Journeys.PlanningMonitoring.Agent do
  @moduledoc "Admits Chat requests and books only the approved slot owned by each request."

  use Jido.Agent, name: "lab_calendar_coordinator", plugins: [Jido.Chat.Plugin]

  alias Jido.{Chat, Joi}
  alias Jido.Lab.Journeys.PlanningMonitoring.Booking

  state do
    schema(Joi.object(%{run: Joi.string(), room: Joi.string()}))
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
      action %{"room_id" => room, "message_id" => message, "text" => "Book the review slot"},
        schema:
          Joi.object(%{
            "room_id" => Joi.string(),
            "message_id" => Joi.string(),
            "text" => Joi.enum(["Book the review slot"])
          }),
        context: context do
        if room == context.agent_state.room do
          Booking.request(context.agent_state.run, room, message)
        else
          {:error, :booking_room_mismatch}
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
        Booking.due(context.agent_state, id, context.calendar)
      end

      state(:unchanged)
      reply("planning.slot.processed", from: output())
    end
  end
end
