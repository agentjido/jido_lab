defmodule Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Review do
  alias Jidoka.UI
  alias Jidoka.UI.{Interaction, Surface, SurfaceCatalog}

  def plan(job, owner) do
    basic = SurfaceCatalog.Basic.catalog()
    capability = SurfaceCatalog.Capability.new!(%{id: "factory.decision", event: "lab.factory.decision"})
    catalog = SurfaceCatalog.new!(basic.id, basic.components, %{capability.id => capability})

    definition =
      UI.define!(
        %{
          name: "factory-plan",
          catalog: catalog.id,
          root: "plan",
          nodes: %{
            "plan" => %{component: "stack", children: ["work", "approve", "reject"]},
            "work" => %{
              component: "text",
              props: %{"text" => "Add setup instructions to README for issue #{job.issue_id}."}
            },
            "approve" => %{
              component: "button",
              props: %{"label" => "Approve plan"},
              events: %{"activate" => "approve"}
            },
            "reject" => %{
              component: "button",
              props: %{"label" => "Reject plan"},
              events: %{"activate" => "reject"}
            }
          },
          intents: %{
            "approve" => %{
              capability: capability.id,
              input: %{"id" => job.id, "base" => job.base, "decision" => "approve"}
            },
            "reject" => %{
              capability: capability.id,
              input: %{"id" => job.id, "base" => job.base, "decision" => "reject"}
            }
          }
        },
        catalog: catalog
      )

    with {:ok, projection} <- UI.project(definition, %{}),
         {:ok, region} <-
           UI.instantiate(projection, id: "plan", owner: owner, revision: 1, catalog: catalog) do
      Surface.compose("factory", region)
    end
  end

  def decision(surface, action) do
    region = surface.regions[surface.root_region]

    interaction =
      Interaction.new!(
        surface_id: surface.id,
        region_id: region.id,
        region_revision: region.revision,
        action_id: action
      )

    UI.Interaction.route(interaction, surface)
  end
end
