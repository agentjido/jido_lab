defmodule Jido.Lab.LocalDecisionLogTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.LocalDecisionLog

  @moduletag :lab_verification

  test "both Realms save the latest decision and its source" do
    assert [
             %{
               "Decision log" => "delivery: Thursday (02.txt)\nreview: Sam (03.txt)",
               "Scripted model review" =>
                 "Both Realms show the latest decisions and their sources."
             },
             %{
               "Follow-up list" =>
                 "Lee | 2026-12-01 | Send the revised drawing\nSam | 2026-12-03 | Confirm the review time",
               "Scripted model review" =>
                 "Both agreed tasks retain their owners and dates. The proposal stays out."
             },
             %{
               "Blocked proposal" => "Friday conflicts with Thursday (02.txt)",
               "Authorized revision" => "Friday (04.txt)",
               "Scheduled delivery" => "Deliver on Friday. Decision source: 04.txt.",
               "Scripted model review" => "The delivery changed after the authorized revision."
             }
           ] = run_default(LocalDecisionLog)
  end

  test "a malformed note fails in both backends" do
    for backend <- [:memory, :local] do
      assert {:error, %{details: %{note: "02.txt"}}} =
               LocalDecisionLog.build(
                 %{"01.txt" => "delivery=Monday", "02.txt" => "invalid"},
                 backend
               )
    end
  end

  test "an invalid agreed due date fails at its source line" do
    assert {:error, %{details: %{line: 2}}} =
             LocalDecisionLog.actions("Meeting notes\nACTION | Lee | 2026-02-30 | Send drawing")
  end

  test "only the authorized revision permits the conflicting proposal on either backend" do
    for backend <- [:memory, :local] do
      assert {:ok,
              %{
                blocked: %{proposed: "Friday", current: "Thursday", source: "02.txt"},
                files: ["01.txt", "02.txt", "03.txt"],
                final_files: ["01.txt", "02.txt", "03.txt", "04.txt", "dispatch.md"],
                accepted: %{day: "Friday", source: "04.txt"},
                previous: "delivery=Thursday",
                revised: "delivery=Friday",
                dispatch: "Deliver on Friday. Decision source: 04.txt."
              }} = LocalDecisionLog.exercise_revision(backend)
    end
  end
end
