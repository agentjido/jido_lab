defmodule Jido.Lab.CodingSessionConsole.Console do
  alias Jidoka.UI
  alias Jidoka.UI.{SurfaceCatalog, Interaction, Renderer.Text, Surface}

  def render(owner, events, request) do
    catalog = catalog()

    view =
      UI.define!(
        %{
          name: "coding-session-console",
          catalog: catalog.id,
          root: "console",
          nodes: %{
            "console" => %{component: "stack", children: ["events", "deny"]},
            "events" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}},
            "deny" => %{
              component: "button",
              props: %{"label" => "Deny write"},
              events: %{"activate" => "deny"}
            }
          },
          intents: %{
            "deny" => %{
              capability: "coding.deny",
              input: %{"request_id" => request.request_id}
            }
          }
        },
        catalog: catalog
      )

    entries =
      for event <- events,
          {label, text} <- detail(event),
          do: %{"label" => label, "value" => text}

    with {:ok, projection} <- UI.project(view, %{"entries" => entries}),
         {:ok, region} <-
           UI.instantiate(projection,
             id: "console",
             owner: owner,
             revision: List.last(events).sequence,
             catalog: catalog
           ),
         {:ok, surface} <- Surface.compose("coding-console", region),
         {:ok, text} <- Text.render(surface, catalog: catalog) do
      {:ok, surface, text}
    end
  end

  def denial(surface) do
    region = surface.regions[surface.root_region]

    Interaction.new!(
      surface_id: surface.id,
      region_id: region.id,
      region_revision: region.revision,
      action_id: "deny"
    )
  end

  defp detail(%{type: :output_text_delta, payload: %{"text" => text}}), do: [{"Text", text}]

  defp detail(%{type: :plan_updated, payload: %{"entries" => entries}}) do
    Enum.map(entries, fn %{"content" => content, "status" => status} ->
      {"Progress", "#{content} (#{status})"}
    end)
  end

  defp detail(%{type: :approval_requested, payload: %{"tool_call" => %{"title" => title}}}),
    do: [{"Permission", title}]

  defp detail(_), do: []

  defp catalog do
    basic = SurfaceCatalog.Basic.catalog()
    capability = SurfaceCatalog.Capability.new!(%{id: "coding.deny", event: "lab.coding_session.deny"})
    SurfaceCatalog.new!(basic.id, basic.components, %{capability.id => capability})
  end
end
