defmodule Jido.Lab.SupportQueueMonitor do
  use Jido.Lab.Scenario

  alias Jido.Connect
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.SupportQueueMonitor.Fixture
  alias Jido.UI
  alias Jido.UI.{Catalog.Basic, Renderer.Text, Surface}

  @successful_time "2026-11-22T12:00:00Z"
  @failed_time "2026-11-22T12:05:00Z"

  defmodule Agent do
    use Jido.Agent, name: "lab_support_queue_monitor"

    state do
      schema(
        Jido.Joi.object(%{
          open: Jido.Joi.integer() |> Jido.Joi.default(0),
          pending: Jido.Joi.integer() |> Jido.Joi.default(0),
          refreshed: Jido.Joi.string() |> Jido.Joi.default("Never"),
          status: Jido.Joi.string() |> Jido.Joi.default("Waiting")
        })
      )
    end

    routes do
      signal_source("/lab/support-queue")

      route "lab.support_queue.refresh", as: :refresh do
        action %{time: time},
          schema: Jido.Joi.object(%{time: Jido.Joi.string()}),
          context: context do
          Jido.Lab.SupportQueueMonitor.refresh(context.agent_state, time, context.fixture)
        end
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "support-queue-monitor",
      primary_agent: %{
        module: Jido.Lab.SupportQueueMonitor.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Keep the last good Zendesk counts when a refresh fails.",
      packages: ~w(jido jido_connect jido_connect_zendesk jido_ui),
      fixture: "Zendesk client with success and failure responses and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Refresh the queue and show a provider failure", &prove/1}]

  def refresh(state, time, fixture) do
    case Connect.invoke(
           Connect.Zendesk,
           "zendesk.ticket.list",
           %{page: 1},
           Fixture.credentials(fixture)
         ) do
      {:ok, %{items: tickets}} ->
        counts = Enum.frequencies_by(tickets, & &1.status)

        {:ok,
         %{
           open: counts["open"] || 0,
           pending: counts["pending"] || 0,
           refreshed: time,
           status: "Current"
         }}

      {:error, _} ->
        {:ok, %{state | status: "Refresh failed"}}
    end
  end

  def exercise do
    Runtime.with_agent(Agent, fn agent ->
      with {:ok, before} <- refresh_and_render(agent, @successful_time, "ready"),
           {:ok, after_failure} <- refresh_and_render(agent, @failed_time, "unavailable") do
        {:ok, %{before: before, after_failure: after_failure}}
      end
    end)
  end

  defp refresh_and_render(agent, time, fixture) do
    signal = Agent.refresh_signal!(%{time: time})

    with {:ok, %{status: :committed}} <-
           Jido.AgentServer.call(agent, signal, context: %{fixture: fixture}) do
      render(Jido.AgentServer.snapshot(agent))
    end
  end

  defp render(snapshot) do
    catalog = Basic.catalog()
    data = snapshot.agent.state

    view =
      UI.define!(
        %{
          name: "support-queue",
          catalog: catalog.id,
          root: "counts",
          nodes: %{
            "counts" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}}
          }
        },
        catalog: catalog
      )

    entries =
      for {label, value} <- [
            {"Open", data.open},
            {"Pending", data.pending},
            {"Last successful refresh", data.refreshed},
            {"Status", data.status}
          ],
          do: %{"label" => label, "value" => to_string(value)}

    with {:ok, projection} <- UI.project(view, %{"entries" => entries}),
         {:ok, region} <-
           UI.instantiate(projection,
             id: "counts",
             owner: snapshot.agent_address,
             revision: snapshot.agent_revision,
             catalog: catalog
           ),
         {:ok, surface} <- Surface.compose("support-queue", region) do
      Text.render(surface, catalog: catalog)
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the error is visible and the last successful counts and time stay the same.",
             result,
             "The refresh error is visible and the last good values remain."
           ) do
      {:ok, state,
       [
         {"Successful refresh", result.before},
         {"Failed refresh", result.after_failure},
         {"Scripted model review", review}
       ]}
    end
  end
end
