defmodule Jido.Lab.Journeys.CustomerCoordination.Agent do
  use Jido.Agent, name: "lab_customer_coordination"

  alias Jido.Lab.FolioTriage.Item
  alias Jido.Lab.Journeys.CustomerCoordination.{Email, Onboarding, Scheduling}

  state do
    schema(
      Jido.Joi.object(%{
        proposal: Jido.Joi.map() |> Jido.Joi.default(%{}),
        status: Jido.Joi.string() |> Jido.Joi.default("waiting"),
        record: Jido.Joi.string() |> Jido.Joi.nullable() |> Jido.Joi.default(nil)
      })
    )
  end

  routes do
    signal_source("/lab/customer-coordination")

    route "lab.email_triage.label", as: :label do
      action %{}, context: context do
        Email.triage(context.credentials)
      end

      state(:unchanged)
      reply("lab.email_triage.labelled", from: output())
    end

    route "lab.calendar.message", as: :message do
      action %{message: message},
        schema:
          Jido.Joi.object(%{
            message:
              Jido.Joi.object(%{
                "room_id" => Jido.Joi.string(),
                "sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()}),
                "text" => Jido.Joi.string(),
                "thread_id" => Jido.Joi.string() |> Jido.Joi.nullable()
              })
          }),
        context: context do
        Scheduling.handle(context.agent_state, message, context.fixture)
      end
    end

    route "lab.onboarding.stage", as: :stage do
      action %{}, context: context do
        Onboarding.stage(context.agent_state, context.fixture)
      end

      state(:unchanged)
      reply("lab.onboarding.staged", from: output())
    end

    route "lab.onboarding.approve" do
      action %{"input" => approval},
        schema:
          Jido.Joi.object(%{"input" => Jido.Joi.object(%{"revision" => Jido.Joi.integer()})}),
        context: context do
        Onboarding.approve(
          context.agent_state,
          approval,
          context.fixture
        )
      end

      state(:unchanged)
      reply("lab.onboarding.approved", from: output())
    end

    route "lab.folio.triage", Item.Jido.Triage, as: :triage do
      state(:unchanged)
      reply("lab.folio.triaged", from: output())
    end
  end
end
