defmodule Jido.Lab.Journeys.ContentPublishing.Finalize do
  alias Jido.Joi
  alias Jido.Lab.Journeys.ContentPublishing.Publishing

  use Jido.Action, name: "finalize_release", schema: Joi.map()

  @impl true
  def run(decision, context), do: Publishing.finish(decision, context.release_services)
end

defmodule Jido.Lab.Journeys.ContentPublishing.Agent do
  @moduledoc "Stages a release and rechecks its source before each announcement."

  use Jido.Agent, name: "lab_content_publisher", plugins: [Jido.AI.Agent.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 1]

  alias Jido.Joi
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.ContentPublishing.{Finalize, Publishing}

  require Finalize

  state do
    schema(Joi.object(%{release_id: Joi.string()}))
  end

  ai do
    reasoning(ReAct)
  end

  routes do
    signal_source("/lab/content-release")

    route "content.release.stage" do
      action %{}, context: context do
        Publishing.stage(context.agent_state.release_id, context.release_services, context)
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
      flow schema: Joi.object(%{}) do
        step "check_approved_source", [], inline: [context: context] do
          Publishing.prepare_finalization(
            context.agent_state.release_id,
            context.release_services
          )
        end

        choice "finish_release" do
          option("return_existing",
            condition: result("check_approved_source", :decision) == :completed,
            action: Finalize,
            params: %{decision: :completed, release: result("check_approved_source", :release)}
          )

          option("announce_to_second_room",
            condition: result("check_approved_source", :decision) == :publish,
            action: Finalize,
            params: %{
              decision: :publish,
              release: result("check_approved_source", :release),
              manifest: result("check_approved_source", :manifest)
            }
          )

          otherwise(
            action: Finalize,
            params: %{decision: :retract, release: result("check_approved_source", :release)}
          )
        end

        output(result("finish_release"))
      end

      state(:unchanged)
      reply("content.release.finalized", from: output())
    end
  end
end
