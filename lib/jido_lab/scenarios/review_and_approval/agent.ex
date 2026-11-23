defmodule Jido.Lab.Journeys.ReviewAndApproval.Agent do
  use Jido.Agent, name: "lab_review_and_approval", plugins: [Jido.Realm.Plugin]

  alias Jido.Lab.DocumentationChecks.Checks
  alias Jido.Lab.Journeys.ReviewAndApproval.{AuditProjection, InvoiceApproval, PolicyEvidence}
  alias JidoWorkSystem.Scenarios.Scenario
  alias Section9.Proposal

  realms do
    realm(:docs, profile: :files)
    realm(:policy, profile: :files)
  end

  state do
    schema(
      Jido.Joi.object(%{
        cursor: Jido.Joi.integer() |> Jido.Joi.default(0),
        decision: Jido.Joi.string() |> Jido.Joi.default("pending"),
        missing: Jido.Joi.string() |> Jido.Joi.default("")
      })
    )
  end

  routes do
    signal_source("/lab/review-and-approval")

    route "lab.risk.verify", as: :verify do
      action %{risk: risk},
        schema: Jido.Joi.object(%{risk: Jido.Joi.string()}),
        context: context do
        {:ok, %{context.agent_state | missing: if(String.trim(risk) == "", do: "Risk", else: "")}}
      end
    end

    route "lab.risk.decide", as: :decide do
      action %{decision: decision},
        schema: Jido.Joi.object(%{decision: Jido.Joi.enum(["revise", "stop"])}),
        context: context do
        if context.agent_state.missing == "Risk" do
          {:ok, %{context.agent_state | decision: decision}}
        else
          {:error, Jido.Error.validation_error("No missing risk section to review")}
        end
      end
    end

    route "lab.work_review.advance", as: :advance do
      action %{},
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), result: Jido.Joi.any()}),
        context: context do
        cursor = context.agent_state.cursor

        case advance(context.story, cursor, []) do
          {:choice, next, _choices, _events} = review ->
            {:ok, %{state: %{context.agent_state | cursor: next}, result: review}}

          {:complete, _events} = review ->
            {:ok, %{state: %{context.agent_state | cursor: cursor}, result: review}}

          {:error, _reason} = error ->
            error
        end
      end

      state(from: output(:state))
      reply("lab.work_review.advanced", from: output())
    end

    route "lab.work_review.decide", as: :decide_work_review do
      action %{choice: choice},
        schema: Jido.Joi.object(%{choice: Jido.Joi.string()}),
        output_schema:
          Jido.Joi.object(%{
            state: Jido.Joi.map(),
            beat: Jido.Joi.atom(),
            status: Jido.Joi.atom()
          }),
        context: context do
        cursor = context.agent_state.cursor

        case Scenario.choose(context.story, cursor, choice) do
          {:beat, beat, :running} ->
            {:ok,
             %{state: %{context.agent_state | cursor: cursor + 1}, beat: beat, status: :running}}

          {:beat, beat, :ended} ->
            {:ok, %{state: %{context.agent_state | cursor: cursor}, beat: beat, status: :ended}}

          {:error, _reason} = error ->
            error
        end
      end

      state(from: output(:state))
      reply("lab.work_review.decided", from: output())
    end

    route "lab.documentation_checks.links", as: :links do
      action %{pages: pages},
        schema: Jido.Joi.object(%{pages: Jido.Joi.list(Jido.Joi.string())}),
        context: context do
        Checks.links(context, pages)
      end

      state(:unchanged)
      reply("lab.documentation_checks.links_checked", from: output())
    end

    route "lab.documentation_checks.labels", as: :labels do
      action %{}, context: context do
        with {:ok, %{content: html}} <- Jido.Realm.file(context, :docs, :read, "contact.html") do
          Checks.labels(html)
        end
      end

      state(:unchanged)
      reply("lab.documentation_checks.labels_checked", from: output())
    end

    route "lab.policy_evidence.answer", as: :answer do
      action %{topics: topics},
        schema: Jido.Joi.object(%{topics: Jido.Joi.list(Jido.Joi.string())}),
        context: context do
        PolicyEvidence.answer(context, topics)
      end

      state(:unchanged)
      reply("lab.policy_evidence.answered", from: output())
    end

    route "lab.policy_evidence.audit", as: :audit do
      action %{claims: claims},
        schema:
          Jido.Joi.object(%{
            claims:
              Jido.Joi.list(
                Jido.Joi.object(%{
                  id: Jido.Joi.string(),
                  citation: Jido.Joi.string() |> Jido.Joi.nullable(),
                  statement: Jido.Joi.string()
                })
              )
          }),
        context: context do
        PolicyEvidence.audit(context, claims)
      end

      state(:unchanged)
      reply("lab.policy_evidence.audited", from: output())
    end

    route "lab.policy_evidence.fact_check", as: :fact_check do
      action %{claims: claims},
        schema:
          Jido.Joi.object(%{
            claims:
              Jido.Joi.list(
                Jido.Joi.object(%{
                  id: Jido.Joi.string(),
                  place: Jido.Joi.string(),
                  year: Jido.Joi.integer(),
                  metric: Jido.Joi.string(),
                  value: Jido.Joi.number()
                })
              )
          }),
        context: context do
        PolicyEvidence.fact_check(context, claims)
      end

      state(:unchanged)
      reply("lab.policy_evidence.fact_checked", from: output())
    end

    route "lab.section9.evaluate_proposal", as: :evaluate do
      action %{proposal: proposal}, schema: Jido.Joi.object(%{proposal: Jido.Joi.map()}) do
        {:ok, %{validation: Proposal.validate(:evaluator, proposal)}}
      end

      state(:unchanged)
      reply("lab.section9.proposal_evaluated", from: output())
    end

    route "lab.invoice.approve" do
      action %{"input" => approval},
        schema:
          Jido.Joi.object(%{
            "input" =>
              Jido.Joi.object(%{
                "id" => Jido.Joi.string(),
                "revision" => Jido.Joi.integer()
              })
          }),
        context: context do
        InvoiceApproval.approve(approval, context[:ui_account])
      end

      state(:unchanged)
      reply("lab.invoice.approved", from: output())
    end

    route "jido.chat.message.received" do
      action input,
        schema:
          Jido.Joi.object(%{
            "room_id" => Jido.Joi.string(),
            "sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()}),
            "text" => Jido.Joi.string()
          }) do
        InvoiceApproval.submit(input)
      end

      state(:unchanged)
      reply("lab.invoice.submitted", from: output())
    end

    route "lab.audit.rebuild", as: :rebuild do
      action %{events: events},
        schema: Jido.Joi.object(%{events: Jido.Joi.list(Jido.Joi.map())}) do
        {:ok, AuditProjection.project(events)}
      end

      state(:unchanged)
      reply("lab.audit.history", from: output())
    end
  end

  def realm_options(bindings \\ %{}) do
    disabled = [root: System.tmp_dir!(), grants: []]
    defaults = %{docs: disabled, policy: disabled}
    [plugin_runtime_options: [{Jido.Realm.Plugin, bindings: Map.merge(defaults, bindings)}]]
  end

  defp advance(story, cursor, events) do
    case Scenario.next(story, cursor) do
      {:beat, beat} -> advance(story, cursor + 1, [beat | events])
      {:choice, choices} -> {:choice, cursor, choices, events}
      :complete -> {:complete, events}
      other -> {:error, other}
    end
  end
end
