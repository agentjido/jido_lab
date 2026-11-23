defmodule Jido.Lab.SupportQueueMonitorTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.SupportQueueMonitor

  @moduletag :lab_verification

  test "a failed refresh displays an error and preserves the last good counts and time" do
    assert [%{"Successful refresh" => success, "Failed refresh" => failed}] =
             run_default(SupportQueueMonitor)

    counts = ["Open: 2", "Pending: 1", "Last successful refresh: 2026-11-22T12:00:00Z"]

    assert String.split(success, "\n", trim: true) == counts ++ ["Status: Current"]
    assert String.split(failed, "\n", trim: true) == counts ++ ["Status: Refresh failed"]
  end
end
