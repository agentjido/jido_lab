# Weather briefing

A standalone Jido agent reads a synthetic forecast. It keeps each local
time and UTC offset, converts the temperature and wind speed when asked
for imperial units, and names the weather condition for each hour.

## Expected result

The workbench shows light snow at 07:00, clear skies at 12:00, and light
rain at 17:00. The verification checks each time, temperature, wind speed,
and condition. It also runs metric mode and sends an unknown condition
code. That request returns an error for the entire briefing.

## Run and verify

Open `/workbench/weather-briefing` and select **Run example**. The model
review uses a scripted response. The forecast comes from a local JSON file.

```sh
mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/weather_briefing
```
