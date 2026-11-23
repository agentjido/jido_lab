defmodule Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.NewsRadar do
  alias Jido.Chat
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.Fixture
  alias Jido.Plugin.Timer

  @start ~U[2026-11-23 13:00:00Z]
  @cron "*/5 * * * *"
  @room "C-NEWS"
  @clocks [4, 5, 5, 16, 15, 20]
  @headlines [
    {3, "N1", "Release candidate available"},
    {6, "N1", "Duplicate release candidate bulletin"},
    {8, "N2", "Maintenance window confirmed"},
    {12, "N4", nil},
    {14, "N3", "Release approved"},
    {23, "N5", "Next release preview"}
  ]
  @expected ["N1", "N2", "N3"]

  defmodule Radar do
    use Jido.Agent, name: "lab_scheduled_news_radar"

    state do
      schema(
        Jido.Joi.object(%{
          last_window: Jido.Joi.any() |> Jido.Joi.required(),
          seen: Jido.Joi.list(Jido.Joi.string()) |> Jido.Joi.default([])
        })
      )
    end

    routes do
      signal_source("/lab/news-radar")

      route "lab.news_radar.tick", as: :tick do
        action input,
          schema:
            Jido.Joi.object(%{
              now: Jido.Joi.struct(DateTime),
              headlines:
                Jido.Joi.list(
                  Jido.Joi.tuple({
                    Jido.Joi.struct(DateTime),
                    Jido.Joi.string(),
                    Jido.Joi.string() |> Jido.Joi.nullable()
                  })
                )
            }),
          context: context,
          output_schema: Jido.Joi.object(%{reply: Jido.Joi.map(), state: Jido.Joi.map()}) do
          Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.NewsRadar.advance(
            context.agent_state,
            input
          )
        end

        state(from: output(:state))
        reply("lab.news_radar.alerts", from: output(:reply))
      end
    end
  end

  def advance(state, %{now: now, headlines: headlines}) do
    case collect_windows(state, now, headlines, []) do
      {:ok, state, alerts} ->
        {:ok, %{state: state, reply: %{alerts: alerts}}}

      {:error, reason} ->
        {:error, Jido.Error.execution_error("News radar could not advance", reason: reason)}
    end
  end

  defp collect_windows(state, now, headlines, alerts) do
    with {:ok, due} <- Timer.next_occurrence(@cron, "Etc/UTC", state.last_window) do
      if DateTime.compare(due, now) == :gt do
        {:ok, state, Enum.reverse(alerts)}
      else
        {seen, alerts} = collect_headlines(headlines, state.seen, alerts, state.last_window, due)
        collect_windows(%{state | last_window: due, seen: seen}, now, headlines, alerts)
      end
    end
  end

  defp collect_headlines(headlines, seen, alerts, previous, due) do
    Enum.reduce(headlines, {seen, alerts}, fn {published, id, headline}, {seen, alerts} ->
      if headline && id not in seen && DateTime.compare(published, previous) == :gt &&
           DateTime.compare(published, due) != :gt do
        alert = "#{id} #{DateTime.to_iso8601(due)} | #{headline}"
        {[id | seen], [alert | alerts]}
      else
        {seen, alerts}
      end
    end)
  end

  def exercise do
    headlines = Enum.map(@headlines, fn {minute, id, text} -> {clock_at(minute), id, text} end)

    Fixture.observe(fn key, _root ->
      Runtime.with_agent(Radar, &run_clock(&1, key, headlines), state: %{last_window: @start})
    end)
  end

  defp run_clock(agent, key, headlines) do
    client = Fixture.slack(key)

    @clocks
    |> Enum.reduce_while({:ok, []}, fn minute, {:ok, ticks} ->
      before = length(Fixture.calls(key))
      signal = Radar.tick_signal!(%{now: clock_at(minute), headlines: headlines})

      with {:ok, %{status: :committed, reply: %{data: %{alerts: alerts}}}} <-
             Jido.AgentServer.call(agent, signal),
           :ok <- send_alerts(client, alerts) do
        posted = key |> Fixture.calls() |> Enum.drop(before)
        {:cont, {:ok, [%{minute: minute, posted: length(posted)} | ticks]}}
      else
        error -> {:halt, {:error, {:news_tick_failed, minute, error}}}
      end
    end)
    |> case do
      {:ok, ticks} ->
        posts = Fixture.calls(key)
        {:ok, %{ticks: Enum.reverse(ticks), posts: posts, counts: count_alerts(posts)}}

      {:error, _} = error ->
        error
    end
  end

  defp send_alerts(client, alerts) do
    Enum.reduce_while(alerts, :ok, fn alert, :ok ->
      case Chat.send_text(client, @room, alert) do
        {:ok, _} -> {:cont, :ok}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  def count_alerts(posts) do
    frequencies =
      Enum.frequencies_by(posts, fn %{text: text} ->
        text |> String.split(" ", parts: 2) |> hd()
      end)

    %{
      missed: Enum.count(@expected, fn id -> Map.get(frequencies, id, 0) == 0 end),
      duplicate: Enum.sum(for {_id, count} <- frequencies, do: count - 1),
      unexpected: frequencies |> Map.drop(@expected) |> Map.values() |> Enum.sum()
    }
  end

  def prove(state) do
    with {:ok, %{counts: counts} = result} <- exercise(),
         %{missed: 0, duplicate: 0, unexpected: 0} <- counts,
         {:ok, review} <-
           ScriptedReview.run(
             "Review Slack posts against the expected news IDs and due windows. Check that the repeated and stale clock times add no posts.",
             Map.put(result, :expected_ids, @expected),
             "Slack received each expected alert once. The jump caught up on both due windows."
           ) do
      {:ok, state,
       [
         {"Missed alerts", counts.missed},
         {"Duplicate alerts", counts.duplicate},
         {"Unexpected alerts", counts.unexpected},
         {"Posts per clock tick", Jason.encode!(result.ticks)},
         {"News alerts in Slack", Enum.map_join(result.posts, "\n", & &1.text)},
         {"Scripted model review", review}
       ]}
    else
      {:error, _} = error -> error
      counts -> {:error, {:incorrect_alert_counts, counts}}
    end
  end

  defp clock_at(minute), do: DateTime.add(@start, minute, :minute)
end
