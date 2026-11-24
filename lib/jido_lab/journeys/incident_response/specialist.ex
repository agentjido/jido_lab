defmodule Jido.Lab.Journeys.IncidentResponse.Specialist do
  @moduledoc "Fetches a dependency report for the incident revision requested by the operator."

  use Jido.Agent, name: "lab_incident_specialist"

  alias Jido.{Connect, Joi, Signal}
  alias Jido.Agent.Directive
  alias Jido.Connect.GitHub.Client.Transport

  state do
    schema(Joi.object(%{component: Joi.string()}))
  end

  routes do
    signal_source("/lab/incident/specialist")

    route "incident.specialist.inspect" do
      action %{revision: revision},
        schema: Joi.object(%{revision: Joi.integer()}),
        context: context do
        component = context.agent_state.component
        %{options: options, transport: transport} = context.services.github

        with {:ok, %{full_name: name, archived: archived}} <-
               Transport.with_request_options(transport, fn ->
                 Connect.invoke(
                   Connect.GitHub,
                   "github.repo.get",
                   %{owner: "lab", name: component},
                   options
                 )
               end) do
          report = %{
            "component" => component,
            "revision" => revision,
            "repo" => name,
            "archived" => archived
          }

          if component == "database" do
            signal =
              Signal.new!("incident.specialist.report", report,
                source: "/lab/incident/specialist"
              )

            {:ok, report, [Directive.emit(signal)]}
          else
            {:ok, report}
          end
        end
      end

      state(:unchanged)
      reply("incident.specialist.report", from: output())
    end
  end
end

defmodule Jido.Lab.Journeys.IncidentResponse.Specialist.Request do
  @moduledoc "Requests one report from the specialist bound for the current incident."

  alias Jido.{Joi, Signal}
  alias Jido.Lab.Runtime

  use Jido.Action,
    name: "request_specialist_report",
    schema: Joi.object(%{component: Joi.enum(["database", "gateway"]), revision: Joi.integer()})

  @impl true
  def run(%{component: component, revision: revision}, %{
        specialists: specialists,
        services: services
      }) do
    with {:ok, agent} <- Map.fetch(specialists, component) do
      signal =
        Signal.new!("incident.specialist.inspect", %{revision: revision}, source: "/lab/incident")

      Runtime.call(agent, signal, context: %{services: services})
    else
      :error -> {:error, :specialist_unavailable}
    end
  end
end
