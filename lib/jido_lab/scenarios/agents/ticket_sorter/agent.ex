defmodule Jido.Lab.TicketSorter.Agent do
  use Jido.Agent, name: "lab_ticket_sorter"

  state do
    schema(Jido.Joi.object(%{labels: Jido.Joi.map() |> Jido.Joi.default(%{})}))
  end

  routes do
    signal_source("/lab/ticket-sorter")

    route "lab.ticket_sorter.sort", as: :sort do
      action %{} do
        {:ok, %{labels: Jido.Lab.TicketSorter.classify()}}
      end
    end

    route "lab.ticket_sorter.correct", as: :correct do
      action %{"input" => %{"ticket" => ticket, "label" => label}},
        schema:
          Jido.Joi.object(%{
            "input" =>
              Jido.Joi.object(%{
                "ticket" => Jido.Joi.string(),
                "label" => Jido.Joi.string() |> Jido.Joi.min(1)
              })
          }),
        context: context do
        %{labels: labels} = context.agent_state

        if Map.has_key?(labels, ticket) do
          {:ok, %{labels: Map.replace!(labels, ticket, label)}}
        else
          {:error, Jido.Error.validation_error("Unknown ticket", ticket: ticket)}
        end
      end
    end
  end
end
