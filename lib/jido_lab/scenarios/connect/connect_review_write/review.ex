defmodule Jido.Lab.ConnectReviewWrite.Review do
  alias Jido.UI
  alias Jido.UI.{Catalog, Interaction, Surface}

  def surface(snapshot) do
    catalog = catalog()
    state = snapshot.agent.state

    definition =
      UI.define!(
        %{
          name: "docs-revision",
          catalog: catalog.id,
          root: "review",
          nodes: %{
            "review" => %{component: "stack", children: ["draft", "approve"]},
            "draft" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}},
            "approve" => %{
              component: "button",
              props: %{"label" => "Approve document revision"},
              events: %{"activate" => "approve"}
            }
          },
          intents: %{
            "approve" => %{
              capability: "docs.approve",
              input: %{"plan" => state.plan.id, "revision" => state.revision}
            }
          }
        },
        catalog: catalog
      )

    data = %{
      "entries" => [
        %{"label" => "Source revision", "value" => state.revision},
        %{"label" => "Draft", "value" => state.draft}
      ]
    }

    with {:ok, projection} <- UI.project(definition, data),
         {:ok, region} <-
           UI.instantiate(projection,
             id: "revision",
             owner: snapshot.agent_address,
             revision: snapshot.agent_revision,
             catalog: catalog
           ) do
      Surface.compose("docs-revision", region)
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
    capability = Catalog.Capability.new!(%{id: "docs.approve", event: "lab.docs_review.approve"})
    Catalog.new!(basic.id, basic.components, %{capability.id => capability})
  end
end
