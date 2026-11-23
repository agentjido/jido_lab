defmodule Jido.Lab.MapRoutingTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.MapRouting
  alias Jido.Lab.MapRouting.Roads

  @moduletag :lab_verification

  test "the route costs seven minutes and the grader reconciles every edge" do
    [open | _] = MapRouting.requests()

    assert {:ok, %{status: :routed, path: [:depot, :river, :market, :clinic] = path, minutes: 7}} =
             MapRouting.route(open)

    assert {:ok, %{minutes: 7, segments: segments}} = Roads.grade(open, path)
    assert Enum.map(segments, & &1.minutes) == [2, 3, 2]
    assert Roads.grade(open, [:depot, :hill, :clinic]) == {:error, {:wrong_cost, 11, 7}}

    assert Roads.grade(open, [:depot, :market, :clinic]) ==
             {:error, {:unknown_road, :depot, :market}}
  end

  test "closing the Market road changes the optimum to eleven minutes" do
    [_open, closed] = MapRouting.requests()

    assert {:ok, %{status: :routed, path: [:depot, :hill, :clinic] = path, minutes: 11}} =
             MapRouting.route(closed)

    assert {:ok, %{minutes: 11}} = Roads.grade(closed, path)

    assert Roads.grade(closed, [:depot, :river, :market, :clinic]) ==
             {:error, {:closed_road, :market, :clinic}}
  end

  test "directed roads and disconnected locations return no route" do
    assert MapRouting.route(%{from: :clinic, to: :depot, closed: []}) ==
             {:ok, %{status: :unreachable}}

    assert MapRouting.route(%{from: :depot, to: :outpost, closed: []}) ==
             {:ok, %{status: :unreachable}}

    assert MapRouting.route(%{from: :depot, to: :missing, closed: []}) ==
             {:ok, %{status: :unknown_location}}
  end
end
