defmodule Jido.Lab.CalendarSchedulingBotTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.CalendarSchedulingBot

  @moduletag :lab_verification
  @start "2026-11-23T10:00:00Z"
  @finish "2026-11-23T10:30:00Z"
  @search {:availability, ["anna", "ben", "lee"], "2026-11-23T09:00:00Z", "2026-11-23T11:00:00Z"}
  @recheck {:availability, ["anna", "ben", "lee"], @start, @finish}
  @reply {:slack, "C1", "1700000000.000001", "Proposed time #{@start} to #{@finish}"}

  test "one slot fits all three calendars and approval creates it once in the right thread" do
    assert {:ok, result} = CalendarSchedulingBot.exercise(false)
    assert result.proposed.status == "proposed"
    assert %{"start" => @start, "end" => @finish} = result.proposed.proposal
    assert result.finished.status == "scheduled"

    assert result.calls == [
             @search,
             @reply,
             @recheck,
             {:event,
              %{calendar_id: "anna", event_id: "labmeeting1", start: @start, end: @finish}}
           ]
  end

  test "an intervening booking makes the approved time unavailable and creates no event" do
    assert {:ok, result} = CalendarSchedulingBot.exercise(true)
    assert result.proposed.status == "proposed"
    assert result.finished.status == "unavailable"
    assert result.calls == [@search, @reply, @recheck]
  end
end
