defmodule Jido.Lab.CustomerOnboardingAssistant.Review do
  alias Jidoka.UI
  alias Jidoka.UI.{Interaction, Surface, SurfaceCatalog}

  def surface(draft, owner) do
    basic = SurfaceCatalog.Basic.catalog()

    capability =
      SurfaceCatalog.Capability.new!(%{id: "onboarding.approve", event: "lab.onboarding.approve"})

    catalog = SurfaceCatalog.new!(basic.id, basic.components, %{capability.id => capability})

    definition =
      UI.define!(
        %{
          name: "onboarding-draft",
          catalog: catalog.id,
          root: "review",
          nodes: %{
            "review" => %{component: "stack", children: ["draft", "approve"]},
            "draft" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}},
            "approve" => %{
              component: "button",
              props: %{"label" => "Approve handoff"},
              events: %{"activate" => "approve"}
            }
          },
          intents: %{
            "approve" => %{capability: capability.id, input: %{"revision" => draft.revision}}
          }
        },
        catalog: catalog
      )

    entries = [
      %{"label" => "Order revision", "value" => draft.source_revision},
      %{"label" => "Draft ID", "value" => draft.draft_id},
      %{"label" => "Checklist", "value" => draft.checklist}
    ]

    with {:ok, projection} <- UI.project(definition, %{"entries" => entries}),
         {:ok, region} <-
           UI.instantiate(projection,
             id: "onboarding",
             owner: owner,
             revision: draft.revision,
             catalog: catalog
           ) do
      Surface.compose("onboarding", region)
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
end
