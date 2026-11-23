defmodule Jido.Lab.Journeys.PlanningAndMonitoring.Weather do
  @conditions %{0 => "Clear", 61 => "Light rain", 71 => "Light snow"}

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
end
