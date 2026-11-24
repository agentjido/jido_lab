defmodule Jido.Lab.Journeys.IncidentResponse.Specialist do
  @moduledoc "Fetches a dependency report for the incident revision requested by the operator."

  use Jido.Agent, name: "lab_incident_specialist"

  alias Jido.{Connect, Joi}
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
          {:ok,
           %{
             "component" => component,
             "revision" => revision,
             "repo" => name,
             "archived" => archived
           }}
        end
      end

      state(:unchanged)
      reply("incident.specialist.report", from: output())
    end
  end
end
