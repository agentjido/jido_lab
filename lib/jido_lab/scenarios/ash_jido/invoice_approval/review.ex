defmodule Jido.Lab.InvoiceApproval.Review do
  alias Jido.UI
  alias Jido.UI.{Catalog, Interaction, Surface}

  def surface(invoice, owner) do
    catalog = catalog()

    definition =
      UI.define!(
        %{
          name: "invoice-approval",
          catalog: catalog.id,
          root: "review",
          nodes: %{
            "review" => %{component: "stack", children: ["details", "approve"]},
            "details" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}},
            "approve" => %{
              component: "button",
              props: %{"label" => "Approve invoice"},
              events: %{"activate" => "approve"}
            }
          },
          intents: %{
            "approve" => %{
              capability: "invoice.approve",
              input: %{"id" => invoice.id, "revision" => invoice.revision}
            }
          }
        },
        catalog: catalog
      )

    data = %{
      "entries" => [
        %{"label" => "Invoice total in cents", "value" => to_string(invoice.total)},
        %{"label" => "Order total in cents", "value" => to_string(invoice.order_total)}
      ]
    }

    with {:ok, projection} <- UI.project(definition, data),
         {:ok, region} <-
           UI.instantiate(projection,
             id: "invoice",
             owner: owner,
             revision: invoice.revision,
             catalog: catalog
           ) do
      Surface.compose("invoice-approval", region)
    end
  end

  def click(surface) do
    region = surface.regions[surface.root_region]

    Interaction.new!(
      surface_id: surface.id,
      region_id: region.id,
      region_revision: region.revision,
      action_id: "approve"
    )
  end

  def catalog do
    basic = Catalog.Basic.catalog()
    capability = Catalog.Capability.new!(%{id: "invoice.approve", event: "lab.invoice.approve"})
    Catalog.new!(basic.id, basic.components, %{capability.id => capability})
  end
end
