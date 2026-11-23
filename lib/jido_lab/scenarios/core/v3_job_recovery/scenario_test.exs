defmodule Jido.Lab.V3JobRecoveryTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.V3JobRecovery

  @moduletag :lab_verification
  @job "batch-27"
  @alert %{reason: "temporarily unavailable", first_attempt: 1}

  test "the pending job survives restart, writes one completion, and skips the replay" do
    assert {:ok, evidence} = V3JobRecovery.exercise()

    assert evidence.before_restart == %{
             pending: [@job],
             attempts: %{@job => 1},
             alerts: %{@job => @alert},
             receipts: %{}
           }

    assert evidence.restored == evidence.before_restart

    assert evidence.outcomes == [
             %{id: @job, status: :retry_pending},
             %{id: @job, status: :completed},
             %{id: @job, status: :replayed}
           ]

    assert evidence.calls == for(attempt <- 1..3, do: %{job_id: @job, attempt: attempt})

    assert evidence.final == %{
             pending: [],
             attempts: %{@job => 3},
             alerts: %{@job => @alert},
             receipts: %{@job => %{job_id: @job, attempt: 3, result: "report complete"}}
           }

    assert evidence.on_disk == evidence.final
  end

  test "continued worker errors leave the job pending without extra alerts or a receipt" do
    assert {:ok, evidence} = V3JobRecovery.exercise(4)

    assert evidence.outcomes == List.duplicate(%{id: @job, status: :retry_pending}, 3)
    assert evidence.calls == for(attempt <- 1..4, do: %{job_id: @job, attempt: attempt})

    assert evidence.on_disk == %{
             pending: [@job],
             attempts: %{@job => 4},
             alerts: %{@job => @alert},
             receipts: %{}
           }
  end

  test "the workbench shows the one alert and the receipt from the verified run" do
    assert [
             %{
               "Restored job" => @job,
               "Alert records" => "1",
               "Completion receipt" => "batch-27 · attempt 3 · report complete",
               "Final queue" => "Empty after replay and another restart"
             }
           ] = run_default(V3JobRecovery)
  end
end
