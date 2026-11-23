defmodule Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.NewsRadarTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.NewsRadar

  @moduletag :lab_verification

  test "the test clock catches up on skipped windows and replay sends no duplicate alerts" do
    assert {:ok, result} = NewsRadar.exercise()

    assert result.ticks == [
             %{minute: 4, posted: 0},
             %{minute: 5, posted: 1},
             %{minute: 5, posted: 0},
             %{minute: 16, posted: 2},
             %{minute: 15, posted: 0},
             %{minute: 20, posted: 0}
           ]

    assert Enum.map(result.posts, &{&1.operation, &1.room, &1.text}) == [
             {"Slack post", "C-NEWS", "N1 2026-11-23T13:05:00Z | Release candidate available"},
             {"Slack post", "C-NEWS", "N2 2026-11-23T13:10:00Z | Maintenance window confirmed"},
             {"Slack post", "C-NEWS", "N3 2026-11-23T13:15:00Z | Release approved"}
           ]

    assert result.counts == %{missed: 0, duplicate: 0, unexpected: 0}
  end

  test "the counters detect a missing alert, duplicate post, and unexpected headline" do
    posts = Enum.map(~w(N1 N1 N3 N4), &%{text: &1 <> " fixture"})
    assert NewsRadar.count_alerts(posts) == %{missed: 1, duplicate: 1, unexpected: 1}
  end
end
