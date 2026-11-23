defmodule Jido.Lab.TicketSorter do
  use Jido.Lab.Scenario

  alias Jido.{AgentServer, UI}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.UI.{Catalog, Interaction, Renderer.Text, Surface}

  @tickets [
    {"1", "Login denied"},
    {"2", "Refund request"},
    {"3", "Screen crashes"},
    {"4", "Password reset"},
    {"5", "Invoice copy"},
    {"6", "Export crashes"}
  ]

  @impl true
  def definition do
    %{
      id: "ticket-sorter",
      primary_agent: %{module: Jido.Lab.TicketSorter.Agent, file: "agent.ex"},
      summary:
        "Sort six support tickets and apply a revision-checked correction through a Jido UI surface.",
      packages: ~w(jido jido_ui),
      fixture: "Six synthetic tickets, a Jido UI review surface, and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Sort and correct tickets", &prove/1}]

  def classify do
    Map.new(@tickets, fn {id, subject} ->
      label =
        cond do
          String.contains?(subject, ["Login", "Password"]) -> "access"
          String.contains?(subject, ["Refund", "Invoice"]) -> "billing"
          String.contains?(subject, "crashes") -> "bug"
        end

      {id, label}
    end)
  end

  def run do
    Runtime.with_agent(Jido.Lab.TicketSorter.Agent, fn agent ->
      signal = Jido.Lab.TicketSorter.Agent.sort_signal!(%{})

      with {:ok, %{status: :committed}} <- AgentServer.call(agent, signal),
           {:ok, before} <- surface(agent),
           click = correction(before),
           {:ok, after_correction} <- apply_click(agent, click),
           {:error, %UI.Error{code: :stale_region}} <- apply_click(agent, click),
           {:ok, ^after_correction} <- surface(agent) do
        {:ok, %{before: before, after: after_correction}}
      else
        unexpected -> {:error, {:unexpected_ticket_sorter_result, unexpected}}
      end
    end)
  end

  defp apply_click(agent, click) do
    with {:ok, current} <- surface(agent),
         {:ok, owner, signal} <- Interaction.route(click, current),
         {:ok, ^agent} <- Jido.resolve_agent(Runtime, owner),
         {:ok, %{status: :committed}} <- AgentServer.call(agent, signal) do
      surface(agent)
    end
  end

  defp surface(agent) do
    snapshot = AgentServer.snapshot(agent)

    entries =
      Enum.map(@tickets, fn {id, subject} ->
        %{"label" => "#{id}. #{subject}", "value" => Map.fetch!(snapshot.agent.state.labels, id)}
      end)

    with {:ok, projection} <- UI.project(view_definition(), %{"entries" => entries}),
         {:ok, region} <-
           UI.instantiate(projection,
             id: "review",
             owner: snapshot.agent_address,
             revision: snapshot.agent_revision,
             catalog: catalog()
           ) do
      Surface.compose("ticket-sorter", region)
    end
  end

  defp correction(surface) do
    region = surface.regions[surface.root_region]

    Interaction.new!(
      surface_id: surface.id,
      region_id: region.id,
      region_revision: region.revision,
      action_id: "correct"
    )
  end

  defp view_definition do
    catalog = catalog()

    UI.define!(
      %{
        name: "ticket-sorter",
        catalog: catalog.id,
        root: "root",
        nodes: %{
          "root" => %{component: "stack", children: ["tickets", "fix"]},
          "tickets" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}},
          "fix" => %{
            component: "button",
            props: %{"label" => "Mark export as feature request"},
            events: %{"activate" => "correct"}
          }
        },
        intents: %{
          "correct" => %{
            capability: "ticket.correct",
            input: %{"ticket" => "6", "label" => "feature request"}
          }
        }
      },
      catalog: catalog
    )
  end

  def catalog do
    basic = Catalog.Basic.catalog()

    capability =
      Catalog.Capability.new!(%{id: "ticket.correct", event: "lab.ticket_sorter.correct"})

    Catalog.new!(basic.id, basic.components, %{capability.id => capability})
  end

  defp prove(state) do
    with {:ok, %{before: before, after: corrected}} <- run(),
         {:ok, initial} <- Text.render(before, catalog: catalog()),
         {:ok, final} <- Text.render(corrected, catalog: catalog()),
         prior = before.regions[before.root_region].revision,
         current = corrected.regions[corrected.root_region].revision,
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the correction changes ticket 6 and advances the revision.",
             %{initial: initial, final: final, prior: prior, current: current},
             "The correction appears on the committed review surface."
           ) do
      {:ok, state,
       [
         {"Initial review", initial},
         {"Corrected review", final},
         {"Revisions", "#{prior} → #{current}"},
         {"Scripted model review", review}
       ]}
    end
  end
end
