defmodule Jido.Lab.DurableGoalsCoachTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.DurableGoalsCoach

  @moduletag :lab_verification

  test "the first check-in after restart uses the updated goal" do
    assert [
             %{
               "First check-in" => "Ask about progress toward this goal: Walk twice a week",
               "Check-in after restart" =>
                 "Ask about progress toward this goal: Walk four times a week",
               "Scripted model review" => "The next check-in uses the revised goal."
             }
           ] = run_default(DurableGoalsCoach)
  end

  test "invalid goals leave the original goal in the checkpoint" do
    for invalid <- [" ", 5] do
      assert {:ok,
              %{
                goal: "Walk twice a week",
                before: prompt,
                after_restart: prompt,
                update_status: :failed
              }} =
               DurableGoalsCoach.exercise(invalid)
    end
  end
end
