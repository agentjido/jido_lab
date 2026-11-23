defmodule Jido.Lab.WeatherBriefing do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../weather.ex"]

  alias Jido.Lab.DurableGoalsCoach.Agent

  alias Jido.Lab.{Runtime, ScriptedReview}

  @forecast_path Path.join(__DIR__, "forecast.json")
  @external_resource @forecast_path
  @forecast @forecast_path |> File.read!() |> Jason.decode!()

  @impl true
  def definition do
    %{
      id: "weather-briefing",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.weather.brief")},
      summary: "Brief three forecast hours with local times, correct units, and conditions.",
      packages: ~w(jido),
      fixture: "Three synthetic forecast hours and scripted model review"
    }
  end

  @impl true
  def steps, do: [{"Ask for a local weather briefing in imperial units", &prove/1}]

  def exercise(units, forecast \\ @forecast) do
    Runtime.with_agent(Agent, fn agent ->
      signal = Agent.brief_signal!(%{forecast: forecast, units: units})

      case Jido.AgentServer.call(agent, signal) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: error}} -> {:error, error}
        {:error, _} = error -> error
      end
    end)
  end

  defp prove(state) do
    with {:ok, result} <- exercise(:imperial),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the local hour, units, and weather condition for each fixture forecast.",
             result,
             "The briefing kept the local time offset, converted the units, and named each condition."
           ) do
      lines =
        Enum.map_join(result.hours, "\n", fn row ->
          "#{row.time} | #{row.temperature} | #{row.wind} | #{row.condition}"
        end)

      {:ok, state,
       [{"Place", result.place}, {"Forecast", lines}, {"Scripted model review", review}]}
    end
  end
end
