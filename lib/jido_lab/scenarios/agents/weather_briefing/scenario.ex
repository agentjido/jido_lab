defmodule Jido.Lab.WeatherBriefing do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}

  @forecast_path Path.join(__DIR__, "forecast.json")
  @external_resource @forecast_path
  @forecast @forecast_path |> File.read!() |> Jason.decode!()
  @conditions %{0 => "Clear", 61 => "Light rain", 71 => "Light snow"}

  defmodule Worker do
    use Jido.Agent, name: "lab_weather_briefing"

    routes do
      signal_source("/lab/weather")

      route "lab.weather.brief", as: :brief do
        action input,
          schema:
            Jido.Joi.object(%{
              units: Jido.Joi.enum([:metric, :imperial]),
              forecast: Jido.Joi.map()
            }) do
          Jido.Lab.WeatherBriefing.brief(input)
        end

        state(:unchanged)
        reply("lab.weather.briefed", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "weather-briefing",
      primary_agent: %{
        module: Jido.Lab.WeatherBriefing.Worker,
        file: "scenario.ex",
        focus: "defmodule Worker do"
      },
      summary: "Brief three forecast hours with local times, correct units, and conditions.",
      packages: ~w(jido),
      fixture: "Three synthetic forecast hours and scripted model review"
    }
  end

  @impl true
  def steps, do: [{"Ask for a local weather briefing in imperial units", &prove/1}]

  def exercise(units, forecast \\ @forecast) do
    Runtime.with_agent(Worker, fn agent ->
      signal = Worker.brief_signal!(%{forecast: forecast, units: units})

      case Jido.AgentServer.call(agent, signal) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: error}} -> {:error, error}
        {:error, _} = error -> error
      end
    end)
  end

  def brief(%{
        units: units,
        forecast: %{
          "place" => place,
          "units" => %{"temperature" => "°C", "wind" => "km/h"},
          "hours" => hours
        }
      })
      when units in [:metric, :imperial] and is_list(hours) do
    Enum.reduce_while(hours, {:ok, []}, fn hour, {:ok, result} ->
      case describe(hour, units) do
        {:ok, row} -> {:cont, {:ok, [row | result]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, rows} -> {:ok, %{place: place, hours: Enum.reverse(rows)}}
      {:error, _} = error -> error
    end
  end

  def brief(_), do: {:error, :invalid_forecast_units}

  defp describe(
         %{"time" => time, "temperature" => temperature, "wind" => wind, "code" => code},
         units
       )
       when is_binary(time) and is_number(temperature) and is_number(wind) and wind >= 0 do
    with {:ok, _, _} <- DateTime.from_iso8601(time),
         {:ok, condition} <- Map.fetch(@conditions, code) do
      {temperature, wind} = measurements(units, temperature, wind)
      {:ok, %{time: time, temperature: temperature, wind: wind, condition: condition}}
    else
      :error -> {:error, {:unknown_forecast_condition, code}}
      {:error, _} -> {:error, {:invalid_forecast_time, time}}
    end
  end

  defp describe(_hour, _units), do: {:error, :invalid_forecast_hour}

  defp measurements(:metric, temperature, wind), do: {"#{temperature} °C", "#{wind} km/h"}

  defp measurements(:imperial, temperature, wind) do
    {"#{round(temperature * 9 / 5 + 32)} °F", "#{round(wind / 1.609344)} mph"}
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
