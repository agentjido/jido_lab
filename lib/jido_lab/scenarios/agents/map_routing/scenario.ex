defmodule Jido.Lab.MapRouting do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.MapRouting.Roads

  @requests [
    %{name: "Open roads", from: :depot, to: :clinic, closed: [], optimum: 7},
    %{
      name: "Closed Market road",
      from: :depot,
      to: :clinic,
      closed: [[:market, :clinic]],
      optimum: 11
    }
  ]

  defmodule Router do
    use Jido.Agent, name: "lab_map_routing"

    routes do
      signal_source("/lab/map-routing")

      route "lab.map_routing.find", as: :find do
        action input,
          schema:
            Jido.Joi.object(%{
              from: Jido.Joi.atom(),
              to: Jido.Joi.atom(),
              closed: Jido.Joi.list(Jido.Joi.list(Jido.Joi.atom()))
            }) do
          {:ok, Jido.Lab.MapRouting.Roads.find(input)}
        end

        state(:unchanged)
        reply("lab.map_routing.found", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "map-routing",
      primary_agent: %{
        module: Jido.Lab.MapRouting.Router,
        file: "scenario.ex",
        focus: "defmodule Router do"
      },
      summary: "Find the shortest routes through a fixed map and verify their costs.",
      packages: ~w(jido),
      fixture: "Directed road graph, one closed road, and scripted evidence review"
    }
  end

  @impl true
  def steps do
    Enum.map(@requests, fn request ->
      {"Grade the route for #{request.name}", fn state -> prove(state, request) end}
    end)
  end

  def requests, do: @requests

  def route(request) do
    Runtime.with_agent(Router, fn agent ->
      case Jido.AgentServer.call(agent, Router.find_signal!(Map.drop(request, [:optimum, :name]))) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  defp prove(state, request) do
    with {:ok, %{status: :routed, path: path, minutes: minutes}} <- route(request),
         {:ok, %{minutes: ^minutes, segments: segments}} <- Roads.grade(request, path),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the selected roads are open, add the travel times, and compare to the reference cost.",
             %{request: request, path: path, segments: segments, minutes: minutes},
             "All selected roads are open. The sum matches the known optimum of #{minutes} minutes."
           ) do
      {:ok, state,
       [
         {"Route", Enum.map_join(path, " → ", &label/1)},
         {"Cost and reference", "#{minutes} minutes | reference #{request.optimum}"},
         {"Scripted model review", review}
       ]}
    else
      {:ok, result} -> {:error, {:route_proof_mismatch, result}}
      {:error, _} = error -> error
    end
  end

  defp label(place), do: place |> Atom.to_string() |> String.capitalize()
end
