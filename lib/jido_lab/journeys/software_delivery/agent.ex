defmodule Jido.Lab.Journeys.SoftwareDelivery.Agent do
  @moduledoc "Routes Chat issues, checked candidates, UI approvals, and draft recovery."

  use Jido.Agent,
    name: "lab_software_factory",
    plugins: [Jido.Chat.Plugin, Jido.AI.Agent.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 1]

  alias Jido.{Chat, Joi}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Lab.Journeys.SoftwareDelivery.{Candidate, Factory}

  state do
    schema(Joi.object(%{job_id: Joi.string()}))
  end

  ai do
    reasoning(ReAct)
  end

  chat do
    connection :issues do
      client(Chat.Telegram.Adapter,
        id: "lab-factory-issues",
        credentials: %{token: "fixture"},
        transport: Jido.Lab.Journeys.SoftwareDelivery.ProviderFixture
      )

      rooms(["42"])
      commands([Chat.SendMessage])
    end
  end

  routes do
    signal_source("/lab/software-factory")

    route "jido.chat.message.received" do
      action message, schema: Chat.Signal.MessageReceived.schema(), context: context do
        Factory.intake(context.agent_state.job_id, message)
      end

      state(:unchanged)
      reply("factory.issue.accepted", from: output())
    end

    route "factory.candidate.prepare" do
      flow schema: Joi.object(%{instruction: Joi.string()}) do
        step "load_pending_job", [], inline: [context: context] do
          Factory.pending_job(context.agent_state.job_id)
        end

        step "run_worker_and_commit",
             [job <- result("load_pending_job"), instruction <- input(:instruction)],
             inline: [context: context] do
          with {:ok, candidate} <- Candidate.prepare(context.factory_services, instruction) do
            {:ok, %{job: job, candidate: candidate}}
          end
        end

        parallel "verify_commit" do
          action "check_committed_bytes",
                 candidate <- result("run_worker_and_commit", :candidate),
                 inline: [context: context] do
            with {:ok, id} <-
                   Candidate.check(
                     context.factory_services.checkout,
                     candidate.candidate,
                     candidate.bytes
                   ) do
              {:ok, %{check_id: id}}
            end
          end

          action "review_committed_paths",
                 candidate <- result("run_worker_and_commit", :candidate),
                 inline: [context: context] do
            %{checkout: root, base: base} = context.factory_services

            with {:ok, id} <- Candidate.review(root, base, candidate.candidate) do
              {:ok, %{review_id: id}}
            end
          end
        end

        step "record_candidate_and_wait",
             [
               preparation <- result("run_worker_and_commit"),
               check <- result("verify_commit", [0, :value]),
               review <- result("verify_commit", [1, :value])
             ],
             inline: [context: context] do
          candidate =
            preparation.candidate |> Map.delete(:bytes) |> Map.merge(check) |> Map.merge(review)

          Factory.record_candidate(preparation.job, candidate, context)
        end

        output(result("record_candidate_and_wait"))
      end

      state(:unchanged)
      reply("factory.candidate.prepared", from: output())
    end

    route "factory.candidate.approve" do
      action %{"input" => input},
        schema: Joi.object(%{"input" => Joi.map()}),
        context: context do
        Factory.approve(context.agent_state.job_id, input)
      end

      state(:unchanged)
      reply("factory.candidate.approved", from: output())
    end

    route "factory.draft.publish" do
      action %{}, context: context do
        Factory.publish(context.agent_state.job_id, context.factory_services)
      end

      state(:unchanged)
      reply("factory.draft.published", from: output())
    end

    route "factory.saved.stage" do
      action %{instruction: instruction},
        schema: Joi.object(%{instruction: Joi.string()}),
        context: context do
        Factory.stage_saved(
          context.agent_state.job_id,
          context.signal.id,
          context.factory_services,
          instruction
        )
      end

      state(:unchanged)
      reply("factory.saved.staged", from: output())
    end

    route "factory.saved.accept" do
      action %{digest: digest}, schema: Joi.object(%{digest: Joi.string()}), context: context do
        Factory.accept_saved(
          context.agent_state.job_id,
          digest,
          context.factory_services,
          context
        )
      end

      state(:unchanged)
      reply("factory.saved.accepted", from: output())
    end

    route "factory.saved.publish" do
      action %{}, context: context do
        Factory.publish_saved(context.agent_state.job_id, context.factory_services)
      end

      state(:unchanged)
      reply("factory.saved.published", from: output())
    end
  end
end
