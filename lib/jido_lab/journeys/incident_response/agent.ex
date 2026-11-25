defmodule Jido.Lab.Journeys.IncidentResponse.Agent do
  @moduledoc "Coordinates a handover, collects specialist results, and routes owner approval."

  use Jido.Agent, name: "lab_incident_coordinator"
  alias Jido.Joi
  alias Jido.Lab.Journeys.IncidentResponse.{Incident, Specialist}

  require Specialist
  require Specialist.Request

  state do
    schema(Joi.object(%{incident: Joi.string()}))
  end

  topology do
    agent :database, Specialist do
      initial_state(%{component: "database"})
    end

    agent :gateway, Specialist do
      initial_state(%{component: "gateway"})
    end

    connections do
      connect("incident.specialist.report", from: :database, to: :root)
    end
  end

  routes do
    signal_source("/lab/incident")

    route "incident.open" do
      action %{}, context: context do
        Incident.start(context.agent_state.incident)
      end

      state(:unchanged)
      reply("incident.opened", from: output())
    end

    route "incident.transfer" do
      action %{owner: owner},
        schema: Joi.object(%{owner: Joi.enum(["night-shift"])}),
        context: context do
        Incident.transfer(context.agent_state.incident, owner, context.services)
      end

      state(:unchanged)
      reply("incident.transferred", from: output())
    end

    route "incident.specialists.collect" do
      flow schema: Joi.object(%{revision: Joi.integer()}) do
        map("collect_reports",
          collection: ["database", "gateway"],
          action: Specialist.Request,
          params: %{component: item(), revision: input(:revision)}
        )

        output(%{reports: result("collect_reports")})
      end

      state(:unchanged)
      reply("incident.specialists.collected", from: output())
    end

    route "incident.specialist.report" do
      action report,
        schema:
          Joi.object(%{
            "component" => Joi.enum(["database", "gateway"]),
            "revision" => Joi.integer(),
            "repo" => Joi.string(),
            "archived" => Joi.boolean(),
            "assessment" => Joi.string() |> Joi.optional(),
            "assessment_request" => Joi.string() |> Joi.optional()
          }),
        context: context do
        Incident.report(context.agent_state.incident, report)
      end

      state(:unchanged)
      reply("incident.specialist.recorded", from: output())
    end

    route "incident.evidence.stage" do
      flow schema: Joi.object(%{}) do
        step "collect_incident_evidence", [], inline: [context: context] do
          Incident.collect_evidence(context.agent_state.incident)
        end

        step "stage_approval_artifact",
             evidence <- result("collect_incident_evidence"),
             inline: [context: context] do
          Incident.stage(context.agent_state.incident, evidence, context.services.realm)
        end

        output(result("stage_approval_artifact"))
      end

      state(:unchanged)
      reply("incident.evidence.staged", from: output())
    end

    route "incident.remediation.approve" do
      action %{"input" => input},
        schema:
          Joi.object(%{
            "input" =>
              Joi.object(%{
                "owner" => Joi.string(),
                "revision" => Joi.integer(),
                "digest" => Joi.string()
              })
          }),
        context: context do
        Incident.approve(context.agent_state.incident, context[:actor], input, context.services)
      end

      state(:unchanged)
      reply("incident.remediation.recorded", from: output())
    end
  end
end
