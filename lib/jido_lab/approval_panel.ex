defmodule Jido.Lab.ApprovalPanel do
  @moduledoc "Routes an approval from a revisioned Jidoka UI Surface."

  alias Jidoka.UI
  alias Jidoka.UI.{Interaction, Surface, SurfaceCatalog}

  def signal(owner, approval, values \\ %{}) do
    with {:ok, surface} <- surface(owner, approval),
         {:ok, ^owner, signal} <- click(surface, values) do
      {:ok, signal}
    end
  end

  def surface(owner, %{id: id, event: event, label: label, input: input, revision: revision}) do
    basic = SurfaceCatalog.Basic.catalog()

    capability =
      SurfaceCatalog.Capability.new!(%{id: id <> ".approve", event: event})

    catalog = SurfaceCatalog.new!(basic.id, basic.components, %{capability.id => capability})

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
           ) do
      Surface.compose(id, region)
    end
  end

  defp click(surface, values) do
    region = surface.regions[surface.root_region]

    params = %{
      "surface_id" => surface.id,
      "region_id" => region.id,
      "region_revision" => Integer.to_string(region.revision),
      "action_id" => "approve",
      "values" => values
    }

    with {:ok, interaction} <- Interaction.from_params(params) do
      Interaction.route(interaction, surface)
    end
  end
end
