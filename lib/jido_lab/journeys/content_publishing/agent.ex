defmodule Jido.Lab.Journeys.ContentPublishing.Agent do
  @moduledoc "Stages a release and rechecks its source before each announcement."

  use Jido.Agent, name: "lab_content_publisher"

  alias Jido.Joi
  alias Jido.Lab.Journeys.ContentPublishing.Publishing

  state do
    schema(Joi.object(%{release_id: Joi.string()}))
  end

  routes do
    signal_source("/lab/content-release")

    route "content.release.stage" do
      action %{}, context: context do
        Publishing.stage(context.agent_state.release_id, context.release_services)
      end

      state(:unchanged)
      reply("content.release.staged", from: output())
    end

    route "content.release.approve" do
      action %{"input" => %{"digest" => digest}},
        schema: Joi.object(%{"input" => Joi.object(%{"digest" => Joi.string()})}),
        context: context do
        Publishing.approve(context.agent_state.release_id, digest, context.release_services)
      end

      state(:unchanged)
      reply("content.release.announced", from: output())
    end

    route "content.release.finalize" do
      action %{}, context: context do
        Publishing.finalize(context.agent_state.release_id, context.release_services)
      end

      state(:unchanged)
      reply("content.release.finalized", from: output())
    end
  end
end
