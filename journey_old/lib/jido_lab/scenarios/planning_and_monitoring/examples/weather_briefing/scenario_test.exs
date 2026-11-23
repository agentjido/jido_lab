defmodule Jido.Lab.WeatherBriefingTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.WeatherBriefing
  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "the workbench presents every hour, local offset, imperial measurement, and condition" do
    assert [%{"Place" => "North Ridge", "Forecast" => report}] = run_default(WeatherBriefing)

    assert String.split(report, "\n") == [
             "2026-11-22T07:00:00-06:00 | 23 °F | 10 mph | Light snow",
             "2026-11-22T12:00:00-06:00 | 32 °F | 0 mph | Clear",
             "2026-11-22T17:00:00-06:00 | 50 °F | 20 mph | Light rain"
           ]
  end

  test "metric mode keeps its source units and the agent rejects an unknown code" do
    assert {:ok, %{hours: [first | _]}} = WeatherBriefing.exercise(:metric)
    assert %{temperature: "-5 °C", wind: "16 km/h", condition: "Light snow"} = first

    forecast = Path.join(__DIR__, "forecast.json") |> File.read!() |> Jason.decode!()
    invalid = update_in(forecast, ["hours", Access.at(1), "code"], fn _ -> 255 end)

    assert {:error,
            %Jido.Error.ExecutionError{details: %{reason: {:unknown_forecast_condition, 255}}}} =
             WeatherBriefing.exercise(:imperial, invalid)
  end
end
