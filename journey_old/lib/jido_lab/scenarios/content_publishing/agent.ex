defmodule Jido.Lab.Journeys.ContentPublishing.Agent do
  use Jido.Agent, name: "lab_content_publishing"

  alias Jido.Lab.Journeys.ContentPublishing.{Contentful, ReleaseNotes, Sanity}

  state do
    schema(
      Jido.Joi.object(%{
        draft: Jido.Joi.map() |> Jido.Joi.default(%{}),
        saved: Jido.Joi.map() |> Jido.Joi.default(%{}),
        review: Jido.Joi.map() |> Jido.Joi.default(%{}),
        approval: Jido.Joi.map() |> Jido.Joi.default(%{}),
        published: Jido.Joi.boolean() |> Jido.Joi.default(false),
        sanity_review: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  routes do
    signal_source("/lab/content-publishing")

    route "jido.chat.message.received" do
      action input,
        schema: Jido.Joi.object(%{"sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()})}),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        ReleaseNotes.stage(context, input)
      end

      state(from: output(:state))
      reply("lab.release_notes.draft", from: output(:reply))
    end

    route "lab.release_notes.approve", as: :approve do
      action input,
        schema: Jido.Joi.object(%{id: Jido.Joi.string(), actor: Jido.Joi.string()}),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        ReleaseNotes.approve(context.agent_state, context.fixture, input)
      end

      state(from: output(:state))
      reply("lab.release_notes.approved", from: output(:reply))
    end

    route "lab.cms.stage", as: :stage do
      action %{},
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        Contentful.stage(context)
      end

      state(from: output(:state))
      reply("lab.cms.review", from: output(:reply))
    end

    route "jido.chat.action.received" do
      action input,
        schema:
          Jido.Joi.object(%{
            "action_id" => Jido.Joi.string(),
            "value" => Jido.Joi.string(),
            "actor_id" => Jido.Joi.string()
          }),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        Contentful.approve(context, input)
      end

      state(from: output(:state))
      reply("lab.cms.approval", from: output(:reply))
    end

    route "lab.cms.tick", as: :tick do
      action %{now: now},
        schema: Jido.Joi.object(%{now: Jido.Joi.struct(DateTime)}),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        Contentful.tick(context, now)
      end

      state(from: output(:state))
      reply("lab.cms.tick.result", from: output(:reply))
    end

    route "lab.sanity.review", as: :review do
      action input,
        schema: Jido.Joi.object(%{mode: Jido.Joi.atom()}),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        Sanity.review(context, input)
      end

      state(from: output(:state))
      reply("lab.sanity.reviewed", from: output(:reply))
    end

    route "lab.sanity.apply", as: :apply do
      action input,
        schema:
          Jido.Joi.object(%{
            id: Jido.Joi.string(),
            draft: Jido.Joi.string(),
            schema: Jido.Joi.string()
          }),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        Sanity.apply_review(context, input)
      end

      state(from: output(:state))
      reply("lab.sanity.applied", from: output(:reply))
    end
  end
end
