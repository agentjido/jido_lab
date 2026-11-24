defmodule Jido.Lab.ApprovalPanel do
  @moduledoc "Routes an approval from a revisioned Jido UI Surface."

  alias Jido.UI
  alias Jido.UI.{Catalog, Interaction, Surface}

  def signal(owner, %{id: id, event: event, label: label, input: input, revision: revision}) do
    basic = Catalog.Basic.catalog()

    capability =
      Catalog.Capability.new!(%{id: id <> ".approve", event: event})

    catalog = Catalog.new!(basic.id, basic.components, %{capability.id => capability})

    definition =
      UI.define!(
        %{
          name: id,
          catalog: catalog.id,
          root: "approve",
          nodes: %{
            "approve" => %{
              component: "button",
              props: %{"label" => label},
              events: %{"activate" => "approve"}
            }
          },
          intents: %{
            "approve" => %{
              capability: capability.id,
              input: input
            }
          }
        },
        catalog: catalog
      )

    with {:ok, projection} <- UI.project(definition, %{}),
         {:ok, region} <-
           UI.instantiate(projection,
             id: id,
             owner: owner,
             revision: revision,
             catalog: catalog
           ),
         {:ok, surface} <- Surface.compose(id, region),
         {:ok, ^owner, signal} <- click(surface) do
      {:ok, signal}
    end
  end

  defp click(surface) do
    region = surface.regions[surface.root_region]

    Interaction.new!(
      surface_id: surface.id,
      region_id: region.id,
      region_revision: region.revision,
      action_id: "approve"
    )
    |> Interaction.route(surface)
  end
end
